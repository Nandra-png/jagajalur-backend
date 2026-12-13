"""The parser must keep giving 39 full / 1 partial / 29 without distance."""
from __future__ import annotations

import json

from jagajalur_worker import reco_parse


def test_parser_counts_on_archive(fixtures_dir):
    items = json.loads((fixtures_dir / "raw" / "08_daftar-laporan.json").read_text())
    assert len(items) == 69

    tally = {"penuh": 0, "sebagian": 0, "tanpa_jarak": 0}
    for x in items:
        parsed = reco_parse.parse(x["laporan_terakhir"].get("rekomendasi") or "")
        components = ((parsed["radius_km"] is not None)
                      + len(parsed["sectors"]) + len(parsed["rivers"]))
        if components == 0:
            tally["tanpa_jarak"] += 1
        elif parsed["unparsed"]:
            tally["sebagian"] += 1
        else:
            tally["penuh"] += 1

    assert tally == {"penuh": 39, "sebagian": 1, "tanpa_jarak": 29}


def test_semeru_marapi_agung(fixtures_dir):
    items = {x["gunung_api"]["code"]: x for x in
             json.loads((fixtures_dir / "raw" / "08_daftar-laporan.json").read_text())}

    semeru = reco_parse.parse(items["SMR"]["laporan_terakhir"]["rekomendasi"])
    assert semeru["radius_km"] == 5.0
    assert len(semeru["sectors"]) == 1
    assert semeru["unparsed"] == []

    marapi = reco_parse.parse(items["MAR"]["laporan_terakhir"]["rekomendasi"])
    assert marapi["radius_km"] == 3.0

    agung = reco_parse.parse(items["AGU"]["laporan_terakhir"]["rekomendasi"])
    assert agung["radius_km"] is None
    assert agung["sectors"] == []
