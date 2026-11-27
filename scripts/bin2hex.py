import struct
import sys


def main():
    if len(sys.argv) != 3:
        sys.exit("Usage: bin2hex.py <input.bin> <output.hex>")

    with open(sys.argv[1], "rb") as f:
        data = f.read()

    data += b"\x00" * ((4 - len(data) % 4) % 4)

    with open(sys.argv[2], "w") as f:
        for (word,) in struct.iter_unpack("<I", data):
            f.write(f"{word:08x}\n")


if __name__ == '__main__':
    main()

