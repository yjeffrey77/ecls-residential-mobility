################################################################################
##
## [ PROJ ] < ECLS-K Residential Mobility >
## [ FILE ] < 05_machine_learning.py >
## [ AUTH ] < Jeffrey Yo >
## [ INIT ] < 12/23/26 >
##
################################################################################

#Goal: This file asks how well kindergarten-entry information plus a child's
#moving history predicts 5th-grade math and reading, and whether a flexible
#model (gradient boosting) beats the linear regression used in 04_models.R. It
#also asks whether knowing a child's moves improves the prediction at all.

#Note: The "# %%" lines split the file into Jupyter cells, so you can use Run
#Cell in VS Code (Interactive window) or run the whole file with python. Run
#the cells in order, with the project folder as the working directory.

#This is a prediction exercise, not a causal one. It shows which early
#signals carry the most information about later scores, and whether the link
#between moves and outcomes is nonlinear. Input is data/ml_data.csv (written by
#04_models.R from the first imputed dataset). Run from the project folder:
#python 05_machine_learning.py

################################################################################

# %%
## ---------------------------
## libraries
## ---------------------------

import sys
from pathlib import Path

import matplotlib

#show figures in the Interactive window; save them only when run as a script
INTERACTIVE = "ipykernel" in sys.modules
if not INTERACTIVE:
    matplotlib.use("Agg")
import matplotlib.pyplot as plt
import numpy as np
import pandas as pd
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import HistGradientBoostingRegressor
from sklearn.inspection import permutation_importance
from sklearn.linear_model import LinearRegression
from sklearn.model_selection import KFold, train_test_split
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder

# %%
## ---------------------------
## directory paths
## ---------------------------

#run from the project folder, so all paths start there
DATA = Path("data/ml_data.csv")
RESULTS = Path("output/results")
FIGURES = Path("output/figures")

# %%
## -----------------------------------------------------------------------------
## Part 1 - Settings
## -----------------------------------------------------------------------------

WEIGHT = "w9c19p_9t29b0"
SEED = 2011

TARGETS = {"math_w9": "5th-grade math", "read_w9": "5th-grade reading"}
CATEGORICAL = ["race", "parent_ed", "locale", "income_group"]
NUMERIC = [
    "cum_moves", "prek_moves", "moved_w4", "moved_w6", "moved_w7", "moved_w8",
    "moved_w9", "math_w1", "read_w1", "social_w1", "extern_w1", "intern_w1",
    "n_lowinc", "age_w1", "male", "low_birth_wt", "multiple_birth", "married_at_birth",
    "parent_employed", "immigrant_hh", "english_home", "first_time_k",
    "special_ed", "private_k",
]
#Parts 5-7 leave out the per-period move indicators. They add up to the same
#information as cum_moves, so keeping them would hide the role of total moves.
PERIOD_MOVES = ["moved_w4", "moved_w6", "moved_w7", "moved_w8", "moved_w9"]
NUMERIC_TOTAL = [c for c in NUMERIC if c not in PERIOD_MOVES]
#Every variable about moving, left out in Part 4 to see what moves add
ALL_MOVES = PERIOD_MOVES + ["cum_moves", "prek_moves"]
NUMERIC_NO_MOVES = [c for c in NUMERIC if c not in ALL_MOVES]
LABELS = {
    "math_w1": "Fall K math score", "read_w1": "Fall K reading score",
    "social_w1": "Fall K social skills", "extern_w1": "Fall K externalizing",
    "intern_w1": "Fall K internalizing", "age_w1": "Age in fall K",
    "cum_moves": "Years with a move (K-5th)", "prek_moves": "Moves before K",
    "n_lowinc": "Rounds below 200% FPL", "parent_ed": "Parent education",
    "race": "Race/ethnicity", "income_group": "Income history",
    "locale": "School locale", "english_home": "English at home",
    "special_ed": "Special education (K)", "first_time_k": "First-time kindergartner",
    "married_at_birth": "Mother married at birth", "immigrant_hh": "Immigrant household",
    "low_birth_wt": "Low birth weight", "private_k": "Private school (K)",
    "parent_employed": "Parent employed", "male": "Male",
    "multiple_birth": "Multiple birth",
    "moved_w4": "Moved K-1st", "moved_w6": "Moved 1st-2nd", "moved_w7": "Moved 2nd-3rd",
    "moved_w8": "Moved 3rd-4th", "moved_w9": "Moved 4th-5th",
}


# %%
## -----------------------------------------------------------------------------
## Part 2 - Helper Functions
## -----------------------------------------------------------------------------


def weighted_metrics(y, pred, w):
    """Survey-weighted RMSE and R-squared, so scores describe the population."""
    resid = y - pred
    rmse = np.sqrt(np.average(resid**2, weights=w))
    r2 = 1 - np.average(resid**2, weights=w) / np.average((y - np.average(y, weights=w)) ** 2, weights=w)
    return rmse, r2


def make_models(numeric=NUMERIC):
    #Linear model: one-hot categories, numeric as-is (mirrors the R models).
    linear = Pipeline([
        ("prep", ColumnTransformer([
            ("cat", OneHotEncoder(drop="first", handle_unknown="ignore"), CATEGORICAL),
            ("num", "passthrough", numeric),
        ])),
        ("model", LinearRegression()),
    ])
    #Gradient boosting handles categories natively and finds interactions and
    #nonlinearities on its own. Early stopping picks the number of trees.
    boosting = Pipeline([
        ("prep", ColumnTransformer([
            ("cat", "passthrough", CATEGORICAL),
            ("num", "passthrough", numeric),
        ], verbose_feature_names_out=False)),
        ("model", HistGradientBoostingRegressor(
            learning_rate=0.05, max_depth=4, max_iter=600, min_samples_leaf=40,
            l2_regularization=1.0, early_stopping=True, validation_fraction=0.15,
            categorical_features=list(range(len(CATEGORICAL))), random_state=SEED)),
    ])
    return {"Linear regression": linear, "Gradient boosting": boosting}


def load_data():
    df = pd.read_csv(DATA)
    for c in CATEGORICAL:
        df[c] = df[c].astype("category").cat.codes  # integer codes for both models
    return df


def cross_validate(df, target):
    """5-fold cross-validated, survey-weighted performance for each model, with
    and without the variables about moving (same folds, so scores are paired)."""
    y, w = df[target].to_numpy(), df[WEIGHT].to_numpy()
    feature_sets = {"With moves": NUMERIC, "Without moves": NUMERIC_NO_MOVES}
    rows = []
    for fold, (tr, te) in enumerate(KFold(5, shuffle=True, random_state=SEED).split(df)):
        for features, numeric in feature_sets.items():
            X = df[CATEGORICAL + numeric]
            for name, model in make_models(numeric).items():
                model.fit(X.iloc[tr], y[tr], model__sample_weight=w[tr])
                rmse, r2 = weighted_metrics(y[te], model.predict(X.iloc[te]), w[te])
                rows.append({"target": target, "features": features, "model": name,
                             "fold": fold, "rmse": rmse, "r2": r2})
    return pd.DataFrame(rows)


def importance_and_dependence(df, target):
    """Permutation importance and the predicted score by number of moves."""
    X, y, w = df[CATEGORICAL + NUMERIC_TOTAL], df[target], df[WEIGHT]
    X_tr, X_te, y_tr, y_te, w_tr, w_te = train_test_split(X, y, w, test_size=0.25, random_state=SEED)
    model = make_models(NUMERIC_TOTAL)["Gradient boosting"]
    model.fit(X_tr, y_tr, model__sample_weight=w_tr)
    imp = permutation_importance(model, X_te, y_te, sample_weight=w_te, n_repeats=10,
                                 random_state=SEED, scoring="neg_root_mean_squared_error")
    importance = pd.DataFrame({"target": target, "feature": X.columns,
                               "rmse_increase": imp.importances_mean,
                               "sd": imp.importances_std})

    #Average predicted score if every child had 0, 1, 2, ... years with a move,
    #holding everything else at its observed value.
    grid = range(int(df["cum_moves"].max()) + 1)
    dependence = []
    for k in grid:
        X_k = X_te.copy()
        X_k["cum_moves"] = k
        dependence.append({"target": target, "cum_moves": k,
                           "predicted": np.average(model.predict(X_k), weights=w_te)})
    return importance, pd.DataFrame(dependence)


# %%
## -----------------------------------------------------------------------------
## Part 3 - Load Data
## -----------------------------------------------------------------------------

RESULTS.mkdir(parents=True, exist_ok=True)
FIGURES.mkdir(parents=True, exist_ok=True)
df = load_data()
df.head()

# %%
## -----------------------------------------------------------------------------
## Part 4 - Cross-Validate Linear Regression vs. Gradient Boosting
## -----------------------------------------------------------------------------

cv = pd.concat([cross_validate(df, t) for t in TARGETS])
summary = cv.groupby(["target", "features", "model"])[["rmse", "r2"]].agg(["mean", "std"]).round(3)
summary.columns = ["_".join(c) for c in summary.columns]
summary.reset_index().to_csv(RESULTS / "ml_cv_metrics.csv", index=False)
print(summary)

#Change in R-squared from adding the moving variables, fold by fold
gain = cv.pivot(index=["target", "model", "fold"], columns="features", values="r2")
gain["r2_gain"] = gain["With moves"] - gain["Without moves"]
gain = gain.groupby(["target", "model"])["r2_gain"].agg(["mean", "min", "max"]).round(4)
gain.reset_index().to_csv(RESULTS / "ml_moves_gain.csv", index=False)
print(gain)

# %%
## -----------------------------------------------------------------------------
## Part 5 - Permutation Importance and Moves Dependence
## -----------------------------------------------------------------------------

parts = [importance_and_dependence(df, t) for t in TARGETS]
importance = pd.concat([p[0] for p in parts])
dependence = pd.concat([p[1] for p in parts])
importance.to_csv(RESULTS / "ml_importance.csv", index=False)
dependence.to_csv(RESULTS / "ml_moves_dependence.csv", index=False)


def finish(fig, name):
    """Save a figure, then show it (Interactive window) or close it (script)."""
    fig.savefig(FIGURES / name, dpi=150)
    if INTERACTIVE:
        plt.show()
    else:
        plt.close(fig)


# %%
## -----------------------------------------------------------------------------
## Part 6 - Figure: Top Predictors
## -----------------------------------------------------------------------------

plt.rcParams.update({"axes.spines.top": False, "axes.spines.right": False})
fig, axes = plt.subplots(1, len(TARGETS), figsize=(9.5, 4.2), sharex=False)
for ax, (t, label) in zip(axes, TARGETS.items()):
    top = importance[importance.target == t].nlargest(10, "rmse_increase").iloc[::-1]
    ax.barh([LABELS.get(f, f) for f in top.feature], top.rmse_increase,
            xerr=top.sd, color="#263445", ecolor="#8fa3ba")
    ax.set_title(label)
    ax.set_xlabel("Increase in RMSE when shuffled (points)")
fig.tight_layout()
finish(fig, "ml_importance.png")

# %%
## -----------------------------------------------------------------------------
## Part 7 - Figure: Predicted Score by Years with a Move
## -----------------------------------------------------------------------------

fig, ax = plt.subplots(figsize=(6, 4))
for t, label in TARGETS.items():
    d = dependence[dependence.target == t]
    ax.plot(d.cum_moves, d.predicted - d.predicted.iloc[0], marker="o", label=label,
            color={"math_w9": "#263445", "read_w9": "#ff8f5e"}[t])
ax.axhline(0, color="grey", lw=0.8)
ax.set_xlabel("Years with a move, K-5th grade")
ax.set_ylabel("Predicted score vs. no moves (points)")
ax.legend(frameon=False)
fig.tight_layout()
finish(fig, "ml_moves_dependence.png")

print("Saved ML results to", RESULTS, "and figures to", FIGURES)

# %%
## -----------------------------------------------------------------------------
## END SCRIPT
## -----------------------------------------------------------------------------
