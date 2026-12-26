"""A picture of the PC's files (.dds, or whatever a mod has put there) or a .png of ours, opened. Used by picture.py and gmod/towndata.py.

  picture(bytes) -> a Pillow image; whatever is wrong raises, there or when it is converted
One picture in ten of the PC's is not compressed (DATA: 250 of the town's 2,457: 32 bits, blue first). Pillow reads those pixel by pixel in Python; here they are taken as they lie. All others are Pillow's.
"""
import io
import struct

import numpy as np
from PIL import Image

HEAD = 128
PLAIN = struct.pack("<8I", 32, 0x41, 0, 32, 0xFF0000, 0xFF00, 0xFF, 0xFF000000)   # from byte 76 on: colours and alpha, no code, 32 bits, where each lies


def picture(b):
    if b[:4] == b"DDS " and b[76:108] == PLAIN:
        h, w = struct.unpack_from("<2I", b, 12)
        if w and h and HEAD + 4 * w * h <= len(b):
            return Image.fromarray(np.frombuffer(b, np.uint8, 4 * w * h, HEAD).reshape(h, w, 4)[..., (2, 1, 0, 3)])
    return Image.open(io.BytesIO(b))
