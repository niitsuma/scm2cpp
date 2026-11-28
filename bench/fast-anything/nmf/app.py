"""NMF by coordinate descent (scikit-learn's solver="cd": Frobenius loss, no
regularization, no shuffling), written plainly: each half step sweeps one
factor's coordinates, component by component, over the Gram of the other."""
import os
for v in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
    os.environ.setdefault(v, "1")
import numpy as np
import numpy.typing as npt


def half_step(X: npt.NDArray[np.float64], W: npt.NDArray[np.float64],
              H: npt.NDArray[np.float64]) -> npt.NDArray[np.float64]:
    """One sweep over W (n x k) for X ~ W H; returns the new W."""
    W = W.copy()
    HHt = H @ H.T
    XHt = X @ H.T
    n, k = W.shape
    for t in range(k):
        hess = HHt[t, t]
        for i in range(n):
            grad = -XHt[i, t] + W[i] @ HHt[:, t]
            if hess != 0.0:
                W[i, t] = max(W[i, t] - grad / hess, 0.0)
    return W


def nmf_cd(X, W, H, iters):
    for _ in range(iters):
        W = half_step(X, W, H)
        H = half_step(X.T, H.T.copy(), W.T).T.copy()
    return W, H


def data(n=600, p=200, k=10, seed=0):
    rng = np.random.default_rng(seed)
    X = rng.random((n, k)) @ rng.random((k, p)) + 0.1 * rng.random((n, p))
    avg = np.sqrt(X.mean() / k)
    H = avg * np.abs(rng.standard_normal((k, p)))
    W = avg * np.abs(rng.standard_normal((n, k)))
    return X, W, H


def main():
    for seed in range(2):
        X, W, H = data(seed=seed)
        W, H = nmf_cd(X, W, H, 50)
        print("err", np.linalg.norm(X - W @ H))


if __name__ == "__main__":
    main()
