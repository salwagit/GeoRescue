import pytest


def valide(message):
    if not isinstance(message, dict):
        return None
    try:
        lat=float(message['lat']); lon=float(message['lon']); mag=float(message['magnitude'])
    except (KeyError,TypeError,ValueError):
        return None
    if not (-90<=lat<=90 and -180<=lon<=180 and 0<=mag<=10): return None
    if not (-8.05<=lon<=-6.95 and 33.20<=lat<=34.05): return None
    return lat,lon,mag


def test_message_valide():
    assert valide({'lat':33.58,'lon':-7.62,'magnitude':6})==(33.58,-7.62,6)

@pytest.mark.parametrize('message',[
    None,{}, {'lat':33.58,'lon':-7.62,'magnitude':'fort'},
    {'lat':35,'lon':-7.62,'magnitude':6},
])
def test_message_invalide(message):
    assert valide(message) is None


def test_doublon_event_id():
    seen=set()
    event='event-123'
    assert event not in seen
    seen.add(event)
    assert event in seen
