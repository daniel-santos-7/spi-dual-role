# spi-dual-role

An SPI port in VHDL-93 that works as a master or as a slave, chosen at run time. SPI mode 0, MSB first, one word of up to `WIDTH` bits per `CS#` frame, single clock domain.

## Usage

Requires GHDL, and Yosys with the GHDL plugin for synthesis.

```sh
make check   # analyse and elaborate
make test    # run the testbench with WIDTH = 16, 32 and 64
make wave    # run it once and save work/spi_port_tb.ghw
make synth   # synthesise and print the cell count
```

## Interface

The top is `rtl/spi_port.vhd`.

| Generic | Default | Meaning |
|---------|---------|---------|
| `WIDTH` | 32 | word size in bits, at least 2 |
| `CNT_BITS` | 6 | width of the bit counts; 2^`CNT_BITS` must exceed `WIDTH` |
| `DIV_BITS` | 8 | width of `sck_div_i` |

| Port | Meaning |
|------|---------|
| `clk_i`, `rst_i` | clock; synchronous reset, active high |
| `role_req_i`, `role_ack_o` | role requested and role in effect: 1 = master, 0 = slave |
| `sck_div_i` | master clock divider: SCK = clk / (2·(`sck_div_i`+1)) |
| `tx_valid_i`, `tx_ready_o` | word offered; one-cycle pulse when it is taken |
| `tx_data_i` | word to send, left-aligned |
| `tx_bits_i` | master frame length; 0 or more than `WIDTH` means `WIDTH` |
| `rx_valid_o` | one-cycle pulse when a frame has ended |
| `rx_data_o`, `rx_bits_o` | word received, right-aligned, and its number of bits |
| `sclk_*`, `cs_n_*`, `mosi_*`, `miso_*` | SPI pins, split into `_i`, `_o` and `_oe` |

The tri-state buffers go outside the port, and `CS#` needs a pull-up. Inputs other than the SPI pins must be synchronous to `clk_i`.

## Rules

- **Send:** hold `tx_valid_i` and the word until `tx_ready_o`. Keep `tx_valid_i` low during reset.
- **Receive:** take the word in the `rx_valid_o` cycle; there is no `rx_ready`.
- **Role:** change `role_req_i` only while `tx_valid_i` is low. The change takes effect between frames, when `role_ack_o` follows. There is no arbitration: become a master only when no other master can start a frame.

With one client per role, select which client's `tx_valid_i` reaches the port with `role_ack_o`. The current RTL supports this (the Leaf SoC's `spi_mux` relies on it), but it is not yet part of the contract.

## Master

A word offered to an idle master starts a frame. Here, 2 bits with `sck_div_i` = 0:

```
cycle        0   1   2   3   4   5   6
tx_valid_i   1   1   0   0   0   0   0
tx_ready_o   0   1   0   0   0   0   0
CS#          1   0   0   0   0   1   1
SCK          0   0   1   0   1   0   0
MOSI         -   b1  b1  b0  b0  -   -
rx_valid_o   0   0   0   0   0   0   1
```

`sck_div_i` is taken as the frame starts. `CS#` stays high for at least 2 cycles between frames; if the slave needs longer, wait before offering the next word.

## Slave

- Offer the reply before `CS#` falls. Without one, the frame sends zeros and gives no `tx_ready_o`; a late reply waits for the next frame.
- Every frame takes a reply and reports a word, even an empty frame. Bits after the first `WIDTH` are dropped, and zeros are sent for them.
- A frame already running when reset ends is ignored.

The host must respect these times, in `clk_i` cycles:

- SCK high and low for at least 5 each (SCK ≤ clk/10)
- at least 5 from the `CS#` fall to the first SCK rise
- at least 4 from the `CS#` rise to selecting another slave on the same MISO

`CS#` cannot be tied low: it delimits the frames.

## License

MIT
