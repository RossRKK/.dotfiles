import importlib.util
import subprocess
from importlib.machinery import SourceFileLoader
from pathlib import Path

import pytest

# The script has no .py suffix, so it is loaded by path.
_loader = SourceFileLoader("nvim_ssh", str(Path(__file__).resolve().parents[1] / "nvim-ssh"))
nvim_ssh = importlib.util.module_from_spec(importlib.util.spec_from_loader("nvim_ssh", _loader))
_loader.exec_module(nvim_ssh)


# prometheus logs in to fish; sh stands for any other machine.
SHELLS = ["sh", "fish"]


@pytest.mark.parametrize("shell", SHELLS)
def test_an_argument_with_spaces_reaches_nvim_whole(shell):
    command = nvim_ssh.ssh_command("prometheus", ["--embed", "--cmd", "let g:neovide = v:true"])

    assert command[:-1] == ["ssh", "-o", "BatchMode=yes", "prometheus", "--"]
    assert remote_argv(shell, command[-1]) == ["--embed", "--cmd", "let g:neovide = v:true"]


@pytest.mark.parametrize("shell", SHELLS)
def test_a_path_with_a_quote_reaches_nvim_whole(shell):
    command = nvim_ssh.ssh_command("prometheus", ["it's here.txt"])

    assert remote_argv(shell, command[-1]) == ["it's here.txt"]


@pytest.mark.parametrize("shell", SHELLS)
@pytest.mark.parametrize("arg", ["a\\b", "trail\\", "it's\\'", "$HOME `x` *"])
def test_backslashes_and_shell_syntax_reach_nvim_unchanged(shell, arg):
    command = nvim_ssh.ssh_command("prometheus", [arg])

    assert remote_argv(shell, command[-1]) == [arg]


def remote_argv(shell: str, remote_command: str) -> list[str]:
    """The arguments nvim gets when shell runs remote_command, with nvim swapped for printf."""
    printf_command = remote_command.replace(" nvim", " printf '%s\\0'", 1)
    out = subprocess.run([shell, "-c", printf_command], capture_output=True, text=True, check=True).stdout
    return out.split("\0")[:-1]
