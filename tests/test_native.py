"""Test packs/BEASTGenes' DLL outside the game, on memory laid out like the game's.

Usage (Windows, 64-bit Python, after a build):
  python tests/test_native.py [BUILD]   (default build)
"""
import ctypes
import struct
import subprocess
import sys
import unittest
from pathlib import Path

BUILD = Path(sys.argv.pop(1) if len(sys.argv) > 1 else "build").resolve()
DLL = str(BUILD / "BEASTGenes" / "native" / "beastgenes.dll")

INTEGER, C_FUNCTION, LUA_CLOSURE, USERDATA = 0x13, 0x16, 0x46, 0x47
MANAGER_FIELD = 0x50
GENES = [(i * 7 + i // 5) % 4 for i in range(60)]
COLOR = [0, 3, 1, 2, 0, 1, 3, 0, 2, 1, 0, 2]
ANIMAL, UNKNOWN = 7, 8


def letters(packed, count):
    return [packed >> (2 * i) & 3 for i in range(count)]


class ReadGenes(unittest.TestCase):
    def setUp(self):
        kernel = ctypes.windll.kernel32
        kernel.VirtualAlloc.restype = ctypes.c_void_p
        kernel.VirtualAlloc.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_uint, ctypes.c_uint]
        self.memory = kernel.VirtualAlloc(None, 0x10000, 0x3000, 0x40)   # read, write and execute
        self.used = 0

        self.dll = ctypes.CDLL(DLL)
        self.dll.ReadGenes.argtypes = [ctypes.c_void_p]
        self.dll.ReadGenes.restype = ctypes.c_int

        self.record, empty = self.new(0x190), self.new(0x190)
        self.put(self.record + 0x1E, bytes(GENES))
        self.put(self.record + 0x5F, bytes(COLOR))
        # cmp rdx,ANIMAL; mov rax,record; je +10; mov rax,empty; ret
        find = self.new(0x40)
        self.put(find, b"\x48\x83\xFA" + bytes([ANIMAL]) + b"\x48\xB8" + struct.pack("<Q", self.record)
                 + b"\x74\x0A\x48\xB8" + struct.pack("<Q", empty) + b"\xC3")

        self.code = self.game_function(find)
        manager = self.new(0x10)
        self.animals = self.new(0x100)
        self.put(self.animals + MANAGER_FIELD, struct.pack("<Q", manager))
        self.userdata = self.new(0x40)
        self.put(self.userdata + 0x30, struct.pack("<Q", self.animals))

    def new(self, size):
        at = self.memory + self.used
        self.used += (size + 15) & ~15
        self.assertLess(self.used, 0x10000)
        return at

    def put(self, at, data):
        ctypes.memmove(at, data, len(data))

    def game_function(self, find, offset=0x1E, field=MANAGER_FIELD):
        """The part of the game's GetGenes that the DLL looks for."""
        code = self.new(0x200)
        call = code + 0x20
        self.put(call, b"\x48\x8B\x4E" + bytes([field])                   # mov rcx,[rsi+field]
                 + b"\x48\x8B\xD7"                                        # mov rdx,rdi
                 + b"\xE8" + struct.pack("<i", find - (call + 12))        # call find
                 + b"\x90\x90\x0F\x10\x40" + bytes([offset]))             # movups xmm0,[rax+offset]
        return code

    def closure(self, *upvalues):
        at = self.new(0x20 + 8 * len(upvalues))
        self.put(at + 10, bytes([len(upvalues)]))
        for i, (value, kind) in enumerate(upvalues):
            slot, upvalue = self.new(0x18), self.new(0x8)
            self.put(slot, struct.pack("<QQi", value, 0, kind))
            self.put(upvalue, struct.pack("<Q", slot))
            self.put(at + 0x20 + 8 * i, struct.pack("<Q", upvalue))
        return at

    def get_genes(self):
        return self.closure((self.code, C_FUNCTION), (self.userdata, USERDATA))

    def call(self, *arguments):
        state, info, stack = self.new(0x30), self.new(0x8), self.new(0x18 * 8)
        for i, (value, kind) in enumerate(arguments, 1):
            self.put(stack + 0x18 * i, struct.pack("<QQi", value, 0, kind))
        top = stack + 0x18 * (len(arguments) + 1)
        self.put(state + 0x10, struct.pack("<Q", top))
        self.put(info, struct.pack("<Q", stack))
        self.put(state + 0x20, struct.pack("<Q", info))

        count = self.dll.ReadGenes(state)
        new_top, = struct.unpack("<Q", ctypes.string_at(state + 0x10, 8))
        self.assertEqual(new_top, top + 0x18 * count)
        results = [struct.unpack("<qqi", ctypes.string_at(top + 0x18 * i, 20)) for i in range(count)]
        self.assertTrue(all(kind == INTEGER for _, _, kind in results))
        return [value for value, _, _ in results]

    def test_an_animal_gives_its_72_letters(self):
        color, low, high = self.call((self.get_genes(), LUA_CLOSURE), (ANIMAL, INTEGER))
        self.assertEqual(letters(color, 12), COLOR)
        self.assertEqual(letters(low, 30) + letters(high, 30), GENES)

    def test_an_unknown_animal_gives_nothing(self):
        self.assertEqual(self.call((self.get_genes(), LUA_CLOSURE), (UNKNOWN, INTEGER)), [])
        self.assertEqual(self.call((self.get_genes(), LUA_CLOSURE), (0, INTEGER)), [])

    def test_a_letter_past_D_gives_nothing(self):
        for at in (0x1E, 0x1E + 59, 0x5F, 0x5F + 11):
            with self.subTest(at=at):
                before = ctypes.string_at(self.record + at, 1)
                self.put(self.record + at, b"\x04")
                self.assertEqual(self.call((self.get_genes(), LUA_CLOSURE), (ANIMAL, INTEGER)), [])
                self.put(self.record + at, before)

    def test_code_it_does_not_know_gives_nothing(self):
        moved = self.game_function(self.memory, offset=0x20)
        before = self.game_function(self.memory, field=0x80)    # 128 bytes before the object, not after
        blank = self.new(0x200)
        for code in (moved, before, blank, 8):
            with self.subTest(code=code):
                closure = self.closure((code, C_FUNCTION), (self.userdata, USERDATA))
                self.assertEqual(self.call((closure, LUA_CLOSURE), (ANIMAL, INTEGER)), [])

    def test_other_upvalues_give_nothing(self):
        for upvalues in ([(self.code, C_FUNCTION)],
                         [(self.userdata, USERDATA), (self.code, C_FUNCTION)],
                         [(self.code, C_FUNCTION), (16, USERDATA)],
                         [(self.code, C_FUNCTION), (self.new(0x40), USERDATA)]):
            with self.subTest(upvalues=upvalues):
                self.assertEqual(self.call((self.closure(*upvalues), LUA_CLOSURE), (ANIMAL, INTEGER)), [])

    def test_other_arguments_give_nothing(self):
        good = (self.get_genes(), LUA_CLOSURE)
        for arguments in ([], [good], [(5, INTEGER), (ANIMAL, INTEGER)], [good, (self.userdata, USERDATA)]):
            with self.subTest(arguments=arguments):
                self.assertEqual(self.call(*arguments), [])


# Loads the DLL with rounding set to "down", then reads the rounding of a new thread
ROUNDING = """
import ctypes, sys, threading
control, mask = ctypes.CDLL("msvcrt")._controlfp, 0x300
control(0x100, mask)
ctypes.CDLL(sys.argv[1])
seen = []
thread = threading.Thread(target=lambda: seen.append(control(0, 0) & mask))
thread.start()
thread.join()
print(seen[0])
"""


class Threads(unittest.TestCase):
    def test_the_game_s_new_threads_keep_their_floating_point_mode(self):
        for name in (DLL, "kernel32.dll"):
            with self.subTest(name=name):
                run = subprocess.run([sys.executable, "-c", ROUNDING, name], capture_output=True, text=True, check=True)
                self.assertEqual(run.stdout.strip(), "0")


if __name__ == "__main__":
    unittest.main()
