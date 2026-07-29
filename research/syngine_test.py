from __future__ import annotations

import numpy as np
from obspy import UTCDateTime
from obspy.clients.fdsn import Client as FDSNClient
from obspy.clients.syngine import Client as SyngineClient

T0 = UTCDateTime("2026-07-28T07:27:15")
LAT, LON, DEPTH_M = 32.671, 130.686, 12000.0
NET, STA, LOC, BAND = "IU", "INCN", "00", "BH"

fdsn = FDSNClient("EARTHSCOPE", timeout=180)
inv = fdsn.get_stations(
    network=NET, station=STA, location=LOC, channel=BAND + "?",
    starttime=T0 - 180, endtime=T0 + 1500, level="response"
)
st = fdsn.get_waveforms(
    NET, STA, LOC, BAND + "?", T0 - 180, T0 + 1500,
    attach_response=False
)
print("RAW", st)
st.merge(method=1, fill_value="interpolate")
st.detrend("demean")
st.detrend("linear")
st.taper(max_percentage=0.03)
st.remove_response(
    inventory=inv, output="DISP", pre_filt=(0.003, 0.005, 0.08, 0.10),
    water_level=60, zero_mean=False, taper=False
)
# BH1/BH2/BHZ -> Z/N/E using channel azimuth and dip from StationXML.
st._rotate_to_zne(inv, components=("Z12", "123"))
st.detrend("demean")
st.detrend("linear")
st.taper(max_percentage=0.03)
st.filter("bandpass", freqmin=0.01, freqmax=0.04, corners=4, zerophase=True)
print("OBS_ZNE", st)
for tr in st:
    print("OBS", tr.id, tr.stats.starttime, tr.stats.endtime, tr.stats.sampling_rate,
          float(np.nanmin(tr.data)), float(np.nanmax(tr.data)), bool(np.all(np.isfinite(tr.data))))

syn = SyngineClient(timeout=600)
ss = syn.get_waveforms_bulk(
    model="ak135f_5s",
    bulk=[{"latitude": 37.477, "longitude": 126.624,
           "networkcode": "XX", "stationcode": "INCN", "locationcode": "SY"}],
    sourcelatitude=LAT, sourcelongitude=LON,
    sourcedepthinmeters=DEPTH_M,
    sourcemomenttensor=[1.0e19, 0.0, 0.0, 0.0, 0.0, 0.0],
    origintime=T0, starttime=-180.0, endtime=1500.0,
    components="ZNE", units="displacement", dt=1.0,
    format="miniseed"
)
print("SYN", ss)
for tr in ss:
    tr.detrend("demean")
    tr.detrend("linear")
    tr.taper(max_percentage=0.03)
    tr.filter("bandpass", freqmin=0.01, freqmax=0.04, corners=4, zerophase=True)
    print("SYN_TRACE", tr.id, tr.stats.starttime, tr.stats.endtime, tr.stats.sampling_rate,
          float(np.nanmin(tr.data)), float(np.nanmax(tr.data)), bool(np.all(np.isfinite(tr.data))))
