"""Build the dev container image, check its tools run, and push it to each reference given."""

import argparse
import subprocess

FLAKE_OUTPUT = ".#devcontainer"

# Each runs inside the image and must exit 0; nvim exits non-zero on any startup error.
SMOKE_TESTS = [
    ["nvim", "--headless", "+if v:errmsg != '' | cquit | endif", "+qall"],
    ["git", "--version"],
    ["fish", "--command", "exit"],
    ["touch", "/home/dev/.probe", "/workspace/.probe"],
]

# As Pod Security "restricted" runs it: no capabilities, no privilege escalation.
RESTRICTED = ["--cap-drop", "ALL", "--security-opt", "no-new-privileges"]


def main() -> None:
    args = parse_args()
    image = load_image(build_image())
    smoke_test(image)
    for reference in args.push:
        push(image, reference)


def parse_args() -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--push",
        action="append",
        default=[],
        metavar="REFERENCE",
        help="push to this image reference, e.g. registry.example/devenv:latest"
        " (repeatable); none builds and tests only",
    )
    return parser.parse_args()


def build_image() -> str:
    return run(["nix", "build", FLAKE_OUTPUT, "--no-link", "--print-out-paths"]).strip()


def load_image(archive: str) -> str:
    # docker prints "Loaded image: <name>:<tag>".
    output = run(["docker", "load", "--input", archive])
    return output.strip().splitlines()[-1].removeprefix("Loaded image: ")


def smoke_test(image: str) -> None:
    for command in SMOKE_TESTS:
        run(["docker", "run", "--rm", *RESTRICTED, image, *command])


def push(image: str, reference: str) -> None:
    run(["docker", "tag", image, reference])
    run(["docker", "push", reference])


def run(command: list[str]) -> str:
    print("+", " ".join(command), flush=True)
    return subprocess.run(command, check=True, stdout=subprocess.PIPE, text=True).stdout


if __name__ == "__main__":
    main()
