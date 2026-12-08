import pytest

from agent_voice.protocol import Hush, Listen, ProtocolError, Speak, Stop, Wake, parse_command


@pytest.mark.parametrize(
    ("line", "command"),
    [
        ('{"type": "listen", "vocabulary": "fishmonger"}', Listen("fishmonger")),
        ('{"type": "stop"}\n', Stop()),
        ('{"type": "speak", "text": "Done."}', Speak("Done.")),
        ('{"type": "hush"}', Hush()),
        ('{"type": "wake"}', Wake()),
    ],
)
def test_commands_parse(line, command):
    assert parse_command(line) == command


@pytest.mark.parametrize(
    "line", ["not json", '{"type": "dance"}', '{"type": "listen"}', '{"type": "listen", "vocabulary": 3}', "[]"]
)
def test_anything_else_is_a_protocol_error(line):
    with pytest.raises(ProtocolError):
        parse_command(line)
