## How it works

This project is a small hardware signer for Schnorr signatures: the host writes a 32 bit secret key `x` and a 32 bit message `m`, and after roughly 21 thousand clock cycles the chip returns the signature `(s, e)`. The parameters are tiny on purpose, so this is a toy rather than something to protect real data with, but every step of the signature is computed on chip, hash included.

### Parameters

We work modulo the prime p = 2^32 - 209, while exponents live modulo q = 2^31 - 105. Since p = 2q + 1, the element g = 4 has order q, and it generates the group we need. Both moduli sit just below a power of two, which is what makes the reduction cheap: 2^32 mod p = 209, so whatever overflows above bit 31 can be folded back by adding a multiple of 209 (see section 14.3.4 of the [*Handbook of Applied Cryptography*](https://cacr.uwaterloo.ca/hac/about/toc/toc14.html)).

### Signing

The hash P is the MiMC permutation ([*MiMC: Efficient Encryption and Cryptographic Hashing with Minimal Multiplicative Complexity*](https://ia.cr/2016/492), ASIACRYPT 2016): starting from the input, each of the 21 rounds computes h = (h + c_i)^3 mod p. Cubing is a permutation of Z_p because gcd(3, p - 1) = 1. Note that we use the bare permutation, without the sponge of MiMC-Hash, so P can be inverted.

A signature is computed in five steps:

1. M = P(m)
2. k = P(x + M) mod p mod q
3. r = g^k mod p
4. e = P(r + M) mod p mod q
5. s = x * e + k mod q

The nonce k is derived from the key and the message instead of a random source, the same idea behind RFC 6979, so the chip needs no random number generator. With `TWIST` high, x in step 2 is replaced by Y^x mod p mod q.

### Datapath

A 32 bit adder for every register would not fit in a single tile, so the design is byte-serial (Hartley and Parhi, *Digit-Serial Computation*, 1995). Four 32 bit ring registers (x, k, m and a working register R) rotate by one byte at every clock, and an 8 bit ALU works on the byte that sits at the head of the ring; after 4 clocks every ring is back in place, holding the new value. Multiplications go through the multiplier one bit at a time from the msb (double, add, reduce, as in Blakley's algorithm), and exponentiations use left-to-right square-and-multiply.

A signature takes about 21,200 clock cycles, and between 25,000 and 30,000 with `TWIST`. The exact count depends on the bits of k (and of x with `TWIST`), so the timing is not constant: one more reason not to use this chip for anything real.

## How to test

The host talks to the chip through `ui_in` (data), `uo_out` (result) and four control pins on `uio`. Only `WRITE` and `START` are synchronized, so `ui_in`, `SELECT` and `TWIST` should be stable before the strobe and stay there until it is released.

1. Reset the chip.
2. Write the key: set `SELECT = 0`, put a byte on `ui_in` and pulse `WRITE`. We write 4 bytes, msb first.
3. Write the message in the same way, with `SELECT = 1`.
4. Set `TWIST` as needed and pulse `START`.
5. Wait 4 clock cycles, then wait for `DONE` to go high.
6. Read the result: with `ui_in[7] = 0`, `ui_in[1:0]` selects the byte (3 is the msb), and `SELECT = 0` reads s while `SELECT = 1` reads e. The byte appears on `uo_out` within 4 clock cycles.

At any time, `ui_in[7] = 1` shows the status on `uo_out`: busy on bit 7, done on bit 6 and twist on bit 5. Keep in mind that `BUSY` reaches the pins one clock after `DONE`, so `DONE` is the signal to poll.

The `test/` folder contains a cocotb test that drives the pins in this way and checks every signature against a Python model of the algorithm.

## External hardware

None: any microcontroller connected to the pins can act as host.
