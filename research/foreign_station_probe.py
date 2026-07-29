from __future__ import annotations

import json
from pathlib import Path

from obspy import UTCDateTime
from obspy.clients.fdsn import Client
from obspy.geodetics import locations2degrees

T0 = UTCDateTime("2026-07-28T07:27:15")
SOURCE_LAT = 32.671
SOURCE_LON = 130.686
CANDIDATES = [
    ("IU", "INCN", "Republic of Korea"),
    ("IU", "TATO", "Taiwan"),
    ("IC", "BJT", "China"),
    ("IC", "MDJ", "China"),
    ("IC", "HIA", "China"),
    ("IC", "ENH", "China"),
    ("IC", "QIZ", "China"),
    ("IU", "ULN", "Mongolia"),
    ("IU", "CHTO", "Thailand"),
    ("IU", "GUMO", "United States (Guam)"),
    ("IU", "PET", "Russia"),
    ("II", "AAK", "Kyrgyzstan"),
    ("II", "WRAB", "Australia"),
]

result = {"events": {}, "stations": []}
for name in ("USGS", "GFZ"):
    try:
        client = Client(name, timeout=120)
        cat = client.get_events(
            starttime=T0 - 120,
            endtime=T0 + 120,
            minmagnitude=5.5,
            latitude=SOURCE_LAT,
            longitude=SOURCE_LON,
            maxradius=5,
        )
        result["events"][name] = str(cat)
        print(f"EVENT {name}\n{cat}")
    except Exception as exc:
        result["events"][name] = {"error": repr(exc)}
        print("EVENT_FAIL", name, repr(exc))

fdsn = None
for base in ("EARTHSCOPE", "IRIS"):
    try:
        fdsn = Client(base, timeout=180)
        print("WAVEFORM_CLIENT", base)
        break
    except Exception as exc:
        print("WAVEFORM_CLIENT_FAIL", base, repr(exc))
if fdsn is None:
    raise RuntimeError("No EarthScope/IRIS FDSN client")

for net, sta, country in CANDIDATES:
    row = {"network": net, "station": sta, "country": country}
    try:
        inv = fdsn.get_stations(
            network=net,
            station=sta,
            location="*",
            channel="BH?,HH?,LH?",
            starttime=T0 - 300,
            endtime=T0 + 1800,
            level="channel",
        )
        channels = []
        station_lat = station_lon = None
        for network in inv:
            for station in network:
                station_lat = float(station.latitude)
                station_lon = float(station.longitude)
                for channel in station:
                    channels.append({
                        "location": channel.location_code,
                        "channel": channel.code,
                        "sample_rate": float(channel.sample_rate),
                    })
        row["latitude"] = station_lat
        row["longitude"] = station_lon
        row["distance_deg"] = locations2degrees(
            SOURCE_LAT, SOURCE_LON, station_lat, station_lon
        )
        row["channels"] = channels

        groups = {}
        for item in channels:
            code = item["channel"]
            if len(code) == 3 and code[:2] in {"BH", "HH", "LH"}:
                groups.setdefault((item["location"], code[:2]), set()).add(code[-1])
        selected = None
        for band in ("BH", "HH", "LH"):
            for location in ("00", "10", "", "01", "20"):
                endings = groups.get((location, band), set())
                if {"Z", "N", "E"}.issubset(endings) or {"Z", "1", "2"}.issubset(endings):
                    selected = (location, band)
                    break
            if selected:
                break
        row["selected"] = selected
        if selected:
            location, band = selected
            stream = fdsn.get_waveforms(
                net,
                sta,
                location,
                band + "?",
                T0 - 180,
                T0 + 1200,
                attach_response=False,
            )
            row["waveform_ids"] = [tr.id for tr in stream]
            row["waveform_npts"] = int(sum(tr.stats.npts for tr in stream))
            print("STATION_OK", net, sta, country, row["distance_deg"], selected, row["waveform_ids"])
        else:
            print("STATION_NO_TRIPLET", net, sta, country, groups)
    except Exception as exc:
        row["error"] = repr(exc)
        print("STATION_FAIL", net, sta, country, repr(exc))
    result["stations"].append(row)

Path("probe.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
print("PROBE_JSON_BEGIN")
print(json.dumps(result, indent=2))
print("PROBE_JSON_END")
