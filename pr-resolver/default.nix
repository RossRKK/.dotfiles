# pr-resolver: fixes a PR's trivial problems in a throwaway worktree and reports the rest; runs the claude, git and gh on PATH.
{
  lib,
  python3Packages,
  git,
}:

python3Packages.buildPythonApplication {
  pname = "pr-resolver";
  version = "0.1.0";
  pyproject = true;
  src = lib.cleanSource ./.;

  build-system = [ python3Packages.setuptools ];
  nativeCheckInputs = [
    python3Packages.pytestCheckHook
    git
  ];

  meta.mainProgram = "pr-resolver";
}
