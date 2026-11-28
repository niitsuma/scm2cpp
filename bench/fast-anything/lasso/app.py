"""Lasso by cyclic coordinate descent over the Gram matrix, written plainly.
Objective: (1/2n)||y - X b||^2 + alpha ||b||_1 (no intercept)."""
import os
for v in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(v, "1")
import numpy as np
import numpy.typing as npt


def lasso_cd(G: npt.NDArray[np.float64], c: npt.NDArray[np.float64], alpha: float,
             tol: float, max_iter: int) -> npt.NDArray[np.float64]:
    p = c.shape[0]
    b = np.zeros(p)
    for _ in range(max_iter):
        maxd = 0.0
        for j in range(p):
            old = b[j]
            rho = c[j] - G[j] @ b + G[j, j] * old
            if rho > alpha:
                new = (rho - alpha) / G[j, j]
            elif rho < -alpha:
                new = (rho + alpha) / G[j, j]
            else:
                new = 0.0
            b[j] = new
            d = abs(new - old)
            if d > maxd:
                maxd = d
        if maxd < tol:
            break
    return b


def data(n=3000, p=300, seed=0):
    rng = np.random.default_rng(seed)
    Z = rng.standard_normal((n, p))
    X = Z.copy()
    for j in range(1, p):
        X[:, j] = 0.95 * X[:, j - 1] + 0.3122 * Z[:, j]
    beta = np.zeros(p)
    beta[rng.choice(p, 8, replace=False)] = rng.standard_normal(8) * 2.0
    y = X @ beta + 0.5 * rng.standard_normal(n)
    return X, y


def alphas(X, y, num=20):
    amax = np.abs(X.T @ y).max() / len(y)
    return amax * np.logspace(-0.3, -3, num)


def main():
    X, y = data()
    n = len(y)
    G = X.T @ X / n
    c = X.T @ y / n
    out = [lasso_cd(G, c, float(a), 1e-10, 100000) for a in alphas(X, y)]
    print("nonzeros", [int((b != 0).sum()) for b in out])


if __name__ == "__main__":
    main()
