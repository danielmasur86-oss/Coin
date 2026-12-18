extends Resource
## Dane realistycznych postaci (z MakeHuman, CC0) przygotowane przez tools/build_people.py
## i tools/convert_people.gd: wspólna topologia powierzchni i kształty wariantów ciała.

## nazwy kości szkieletu Kenney (indeks = indeks wiązania skóry)
@export var bones: PackedStringArray
## nazwa powierzchni → {uv, uv2, col, bones, weights, idx}
@export var topo: Dictionary
## nazwa wariantu → {rests: Array[Transform3D], binds: Array[Transform3D], female: bool,
##   surfaces: {nazwa → {pos, nrm[, bones, weights]}}}
@export var variants: Dictionary
