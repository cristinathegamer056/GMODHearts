"""kh2params: GMODHearts' KH2 params bake (KH2 tables + body_<name> -> <out>/params/*.json).

Our own rewrite of tvllerr's params_bake (Tears of the Keyblade), which was the reference: we ran it and checked our
output against its files, byte for byte. It is not a clean-room work: its --help text and one docstring line were seen
while this was written. What was seen and what still matches: docs/formats/kh2params-outputs.md.
"""
TOOL = "builder/kh2params"
