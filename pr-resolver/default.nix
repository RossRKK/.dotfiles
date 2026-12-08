# pr-resolver: nitpick's push-and-watch resolver. Given a PR's failing check, review
# thread, top-level comment, conflict or restack, it fixes what's trivial in a throwaway worktree and
# reports the rest. Runs the claude, git and gh on the user's PATH.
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
