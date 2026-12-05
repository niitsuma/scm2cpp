"""The package against fast-anything's Rust ports, on one core.

fast-anything (https://github.com/EL4CTEO/fast-anything) has a coding
agent port the hottest function of an app to Rust and checks the port
on recorded calls.  It ports only the app's own code, so each problem is
written plainly in numpy in <case>/app.py.  To make the ports:

    cd bench/fast-anything/lasso && fast-anything go --agent claude -- python app.py
    cd bench/fast-anything/nmf   && fast-anything go --agent claude -- python app.py

(`go` appends a few lines to app.py that import the port from
<case>/.fast/lib; `fast-anything disable` takes them out again).  Then

    python bench/fast-anything/compare.py

times every side in a fresh process, best of three after one untimed
run, and prints the times and the agreement.  The plain Python is
timed with FAST_ANYTHING_DISABLE=1; a side whose port was not made is
timed as plain Python and marked so.

Lasso: 20 penalties, each solved from zero, 3,000 x 300 with
correlated columns (each column 0.95 times the previous plus noise).
The plain code and its port form X'X once and sweep it to a largest
step of 1e-10; CovLasso forms it once too (tol 1e-8); scikit-learn's
Lasso is timed at its defaults (tol 1e-4) and with the Gram given;
GramLasso, the estimator form, forms X'X in every fit.  Agreement: the
largest relative difference of the objective from CovLasso's.

NMF: scikit-learn's solver="cd", Frobenius loss, 50 iterations from
the same W and H (init="custom", tol=0), 600 x 200, 10 components.
Agreement: the largest difference of W and H from scikit-learn's.
"""
import json
import os
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SIDES = {"lasso": ["python", "port", "skl", "sklgram", "cov", "gram"],
         "nmf": ["python", "port", "skl", "cdnmf"]}
NAMES = {"python": "plain Python", "port": "its fast-anything port",
         "skl": "sklearn (defaults)", "sklgram": "sklearn, Gram given",
         "cov": "CovLasso.fit_path_batch", "gram": "GramLasso per penalty",
         "cdnmf": "CDNMF (blas)"}


def one(case, side, out):
    for v in ("OMP_NUM_THREADS", "OPENBLAS_NUM_THREADS", "MKL_NUM_THREADS"):
        os.environ[v] = "1"
    import numpy as np
    sys.path.insert(0, os.path.join(HERE, case))
    os.chdir(os.path.join(HERE, case))
    import app
    ported = getattr(app, "lasso_cd" if case == "lasso" else "nmf_cd").__module__ != "app"

    def best(f, reps=3):
        f()
        ts = []
        for _ in range(reps):
            t0 = time.perf_counter()
            res = f()
            ts.append(time.perf_counter() - t0)
        return min(ts), res

    if case == "lasso":
        X, y = app.data()
        n = len(y)
        A = [float(a) for a in app.alphas(X, y)]
        if side in ("python", "port"):
            def run():
                G = X.T @ X / n
                c = X.T @ y / n
                return [app.lasso_cd(G, c, a, 1e-10, 100000) for a in A]
        elif side in ("skl", "sklgram"):
            from sklearn.linear_model import Lasso

            def run():
                kw = {"precompute": X.T @ X} if side == "sklgram" else {}
                return [Lasso(alpha=a, fit_intercept=False, **kw).fit(X, y).coef_ for a in A]
        elif side == "cov":
            from scm2cpp_learn import CovLasso

            def run():
                return list(CovLasso(X, y).fit_path_batch(np.asarray(A), force_cpu=True))
        else:
            from scm2cpp_learn import GramLasso

            def run():
                return [GramLasso(alpha=a, fit_intercept=False).fit(X, y).coef_ for a in A]
        t, B = best(run)
        obj = [float(0.5 * (y - X @ b) @ (y - X @ b) / n + a * np.abs(b).sum()) for b, a in zip(B, A)]
        res = {"seconds": t, "obj": obj}
    else:
        X, W0, H0 = app.data(seed=0)
        it = 50
        if side in ("python", "port"):
            def run():
                return app.nmf_cd(X, W0.copy(), H0.copy(), it)
        else:
            if side == "skl":
                from sklearn.decomposition import NMF as cls
                kw = {"solver": "cd"}
            else:
                from scm2cpp_learn import CDNMF as cls
                kw = {"backend": "blas"}

            def run():
                m = cls(10, init="custom", tol=0.0, max_iter=it, **kw)
                W = m.fit_transform(X, W=W0.copy(), H=H0.copy())
                return W, m.components_
        t, (W, H) = best(run)
        np.save(out + ".W.npy", W)
        np.save(out + ".H.npy", H)
        res = {"seconds": t}
    res["ported"] = ported
    json.dump(res, open(out, "w"))


def main():
    if len(sys.argv) == 4:
        one(*sys.argv[1:])
        return
    import numpy as np
    tmp = tempfile.mkdtemp()
    for case, sides in SIDES.items():
        R = {}
        for side in sides:
            out = os.path.join(tmp, case + "-" + side)
            env = dict(os.environ)
            if side == "python":
                env["FAST_ANYTHING_DISABLE"] = "1"
            subprocess.run([sys.executable, __file__, case, side, out], env=env, check=True)
            R[side] = json.load(open(out))
        print("%s (milliseconds; agreement)" % case)
        for side in sides:
            r = R[side]
            if case == "lasso":
                ref = np.array(R["cov"]["obj"])
                d = np.max(np.abs(np.array(r["obj"]) - ref) / ref)
            else:
                ref = os.path.join(tmp, "nmf-skl")
                me = os.path.join(tmp, "nmf-" + side)
                d = max(np.abs(np.load(me + ".W.npy") - np.load(ref + ".W.npy")).max(),
                        np.abs(np.load(me + ".H.npy") - np.load(ref + ".H.npy")).max())
            note = "" if side != "port" or r["ported"] else "  (no port: plain Python)"
            print("  %-26s %9.1f  %.1e%s" % (NAMES[side], 1000 * r["seconds"], d, note))


if __name__ == "__main__":
    main()
