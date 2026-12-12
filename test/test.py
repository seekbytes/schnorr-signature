# Copyright (c) 2026 Nicolò Altamura
# SPDX-License-Identifier: Apache-2.0

import random

import cocotb
from cocotb.clock import Clock
from cocotb.triggers import ClockCycles, RisingEdge, with_timeout

from schnorr_model import sign, verify

# uio_in bits
STROBE = 0
START = 1
TWIST = 2
SELECT = 3

# 2 clocks of pin sync, then up to 4 for the byte slot: 12 leaves margin
STROBE_HIGH_CLOCKS = 12
STROBE_LOW_CLOCKS = 6
START_HIGH_CLOCKS = 6
# busy and done are valid 4 clocks after start (project.v)
STATUS_SETTLE_CLOCKS = 4
# a read byte is captured once per 4 clock pass
READ_SETTLE_CLOCKS = 10
# uo_out switches to status combinationally
STATUS_READ_CLOCKS = 2
# about 30k clocks at 10 us each, so 1 s is plenty
SIGNATURE_TIMEOUT_MS = 1000


async def setup(dut):
    cocotb.start_soon(Clock(dut.clk, 10, unit="us").start())
    dut.ena.value = 1
    dut.ui_in.value = 0
    dut.uio_in.value = 0
    dut.rst_n.value = 0
    await ClockCycles(dut.clk, 10)
    dut.rst_n.value = 1
    await ClockCycles(dut.clk, 5)


def set_uio(dut, *, strobe=0, start=0, twist=0, select=0):
    dut.uio_in.value = (strobe << STROBE) | (start << START) | (twist << TWIST) | (select << SELECT)


async def write_word(dut, value, select):
    # msb first, one byte per strobe
    for i in (3, 2, 1, 0):
        dut.ui_in.value = (value >> (8 * i)) & 0xFF
        set_uio(dut, strobe=1, select=select)
        await ClockCycles(dut.clk, STROBE_HIGH_CLOCKS)
        set_uio(dut, strobe=0, select=select)
        await ClockCycles(dut.clk, STROBE_LOW_CLOCKS)


async def read_word(dut, select):
    value = 0
    for i in (3, 2, 1, 0):
        dut.ui_in.value = i
        set_uio(dut, select=select)
        await ClockCycles(dut.clk, READ_SETTLE_CLOCKS)
        value = (value << 8) | dut.uo_out.value.to_unsigned()
    return value


async def read_status(dut):
    dut.ui_in.value = 0x80
    await ClockCycles(dut.clk, STATUS_READ_CLOCKS)
    status = dut.uo_out.value.to_unsigned()
    return (status >> 7) & 1, (status >> 6) & 1, (status >> 5) & 1


async def run_signature(dut, x, m, twist):
    await write_word(dut, x, select=0)
    await write_word(dut, m, select=1)

    set_uio(dut, start=1, twist=twist)
    await ClockCycles(dut.clk, START_HIGH_CLOCKS)
    set_uio(dut, twist=twist)

    await ClockCycles(dut.clk, STATUS_SETTLE_CLOCKS)
    assert dut.busy.value == 1
    assert dut.done.value == 0

    await with_timeout(RisingEdge(dut.done), SIGNATURE_TIMEOUT_MS, "ms")
    await ClockCycles(dut.clk, STATUS_SETTLE_CLOCKS)

    busy, done, signed_with_twist = await read_status(dut)
    assert (busy, done, signed_with_twist) == (0, 1, twist)

    s = await read_word(dut, select=0)
    e = await read_word(dut, select=1)
    return s, e


async def check(dut, x, m, twist):
    s, e = await run_signature(dut, x, m, twist)
    expected_s, expected_e = sign(x, m, twist=bool(twist))
    dut._log.info(f"twist={twist} x={x:08x} m={m:08x} -> s={s:08x} e={e:08x}")
    assert (s, e) == (expected_s, expected_e), f"model: s={expected_s:08x} e={expected_e:08x}"
    assert verify(x, m, s, e)


@cocotb.test()
async def test_sign(dut):
    await setup(dut)
    for x, m in [(0x12345678, 0xDEADBEEF), (0, 0), (0xFFFFFFFF, 0xFFFFFFFF), (1, 1)]:
        await check(dut, x, m, twist=0)


@cocotb.test()
async def test_twist(dut):
    await setup(dut)
    for x, m in [(0x12345678, 0xDEADBEEF), (0, 0), (0xFFFFFFFF, 0xFFFFFFFF)]:
        await check(dut, x, m, twist=1)


@cocotb.test()
async def test_random(dut):
    await setup(dut)
    rng = random.Random(1)
    for _ in range(4):
        x, m = rng.getrandbits(32), rng.getrandbits(32)
        await check(dut, x, m, twist=rng.getrandbits(1))
