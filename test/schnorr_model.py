# Copyright (c) 2026 Nicolò Altamura
# SPDX-License-Identifier: Apache-2.0

# reference model, written from the formulas in the src/ headers

P_MOD = 2**32 - 209
Q_MOD = 2**31 - 105
G = 4
Y = 0x03C29021
MIMC_ROUNDS = 21


def _round_constants():
    # 5 bit LFSR from 0x01, new bit = bit 4 ^ bit 2, the last round is 0x0D
    rounds = [0x01]
    for _ in range(MIMC_ROUNDS - 1):
        r = rounds[-1]
        rounds.append(((r << 1) & 0x1F) | (((r >> 4) ^ (r >> 2)) & 1))
    if rounds[-1] != 0x0D:
        msg = f"last MiMC round is {rounds[-1]:#04x}, expected 0x0D"
        raise ValueError(msg)
    # c_i = {round, 3'b111} ^ 0x5A
    return tuple((((r << 3) | 0x7) ^ 0x5A) & 0xFF for r in rounds)


ROUND_CONSTANTS = _round_constants()


def mimc(v):
    h = v % P_MOD
    for c in ROUND_CONSTANTS:
        h = pow((h + c) % P_MOD, 3, P_MOD)
    return h


def sign(x, m, *, twist=False):
    hm = mimc(m)
    seed = pow(Y, x, P_MOD) % Q_MOD if twist else x
    k = mimc(seed + hm) % Q_MOD
    r = pow(G, k, P_MOD)
    e = mimc(r + hm) % Q_MOD
    s = (x * e + k) % Q_MOD
    return s, e


def verify(x, m, s, e):
    # g^s = r * X^e, so r = g^s * X^-e
    pub = pow(G, x, P_MOD)
    r = pow(G, s, P_MOD) * pow(pub, -e, P_MOD) % P_MOD
    return mimc(r + mimc(m)) % Q_MOD == e
