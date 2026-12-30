# spi-dual-role

An SPI port in VHDL-93 that works as a master or as a slave, with one set of pins and one shift core. The role is chosen at run time.

- SPI mode 0, MSB first, one word of up to `WIDTH` bits per `CS#` frame
- Slave out of reset; the role only changes between frames
- The same client interface in both roles: `tx_*` to send, `rx_*` to receive
- Single clock domain: the slave oversamples the pins with the system clock
- Run-time SCK divider for the master
- No tri-state inside: every pin is split into `_i`, `_o` and `_oe`

**Contents:** [Quick start](#quick-start) · [Instantiation](#instantiation) · [Interface](#interface) · [Client rules](#client-rules) · [Master](#master) · [Slave](#slave) · [Limitations](#limitations) · [Testbench](#testbench) · [Files](#files)

## Quick start

Requires GHDL, and Yosys with the GHDL plugin for synthesis.

| Command | What it does |
|---------|--------------|
| `make check` | analyse and elaborate `spi_port` |
| `make sim` | run the testbench; ends with `TB: PASS` |
| `make test` | `make sim` with `WIDTH` = 16, 32 and 64 |
| `make wave` | `make sim`, plus the waveform `work/spi_port_tb.ghw` |
| `make synth` | synthesise `spi_port` with Yosys and print the cell count |
| `make clean` | remove the generated files |

`check` and `synth` take another module with `TOP`, for example `make synth TOP=spi_ctrl`. With the default generics `spi_port` takes 350 Yosys generic cells.

## Instantiation

The tri-state buffers go outside the port. `CS#` needs a pull-up, since nobody drives it while every port on the bus is a slave.

```vhdl
spi: entity work.spi_port port map (
    clk_i      => clk,
    rst_i      => rst,
    role_req_i => role_req,
    sck_div_i  => sck_div,
    sclk_i     => sclk_pad,
    cs_n_i     => cs_n_pad,
    mosi_i     => mosi_pad,
    miso_i     => miso_pad,
    tx_valid_i => tx_valid,
    tx_data_i  => tx_data,
    tx_bits_i  => tx_bits,
    role_ack_o => role_ack,
    sclk_o     => sclk,
    sclk_oe    => sclk_oe,
    cs_n_o     => cs_n,
    cs_n_oe    => cs_n_oe,
    mosi_o     => mosi,
    mosi_oe    => mosi_oe,
    miso_o     => miso,
    miso_oe    => miso_oe,
    tx_ready_o => tx_ready,
    rx_data_o  => rx_data,
    rx_bits_o  => rx_bits,
    rx_valid_o => rx_valid
);

sclk_pad <= sclk when sclk_oe = '1' else 'Z';
cs_n_pad <= cs_n when cs_n_oe = '1' else 'Z';
mosi_pad <= mosi when mosi_oe = '1' else 'Z';
miso_pad <= miso when miso_oe = '1' else 'Z';
```

## Interface

### Generics

| Generic | Default | Meaning |
|---------|---------|---------|
| `WIDTH` | 32 | word size in bits, at least 2 |
| `CNT_BITS` | 6 | width of the bit counts; 2^`CNT_BITS` must exceed `WIDTH` |
| `DIV_BITS` | 8 | width of `sck_div_i` |

### Ports

All inputs except the SPI pins must be synchronous to `clk_i`.

| Port | Dir | Meaning |
|------|-----|---------|
| **System** | | |
| `clk_i` | in | system clock |
| `rst_i` | in | synchronous reset, active high |
| **Role** | | |
| `role_req_i` | in | requested role: 1 = master, 0 = slave |
| `role_ack_o` | out | role in effect |
| `sck_div_i` | in | master SCK half-period minus one, in `clk_i` cycles: SCK = clk / (2·(`sck_div_i`+1)) |
| **Send** | | |
| `tx_valid_i` | in | a word is offered |
| `tx_data_i` | in | the word, left-aligned (its MSB goes out first) |
| `tx_bits_i` | in | master only: frame length in bits; 0 or more than `WIDTH` means `WIDTH` |
| `tx_ready_o` | out | one-cycle pulse: the word was taken |
| **Receive** | | |
| `rx_valid_o` | out | one-cycle pulse: a frame has ended |
| `rx_data_o` | out | the word received, right-aligned |
| `rx_bits_o` | out | number of bits received, 0 to `WIDTH` |
| **SPI pins** | | each pin has `_i` (in), `_o` (out) and `_oe` (out, 1 = drive) |
| `sclk_*`, `cs_n_*`, `mosi_*` | | driven as master |
| `miso_*` | | driven as slave, only while selected |

## Client rules

There are no buffers: a word is taken as its frame starts and reported as its frame ends.

**Sending**
- Hold `tx_valid_i`, `tx_data_i` and `tx_bits_i` until `tx_ready_o` pulses, in the cycle after the frame starts.
- If `tx_valid_i` is low as the frame starts (an underrun, slave only), the frame sends zeros and `tx_ready_o` does not pulse. A word offered later waits for the next frame.
- Keep `tx_valid_i` low during reset.

**Receiving**
- Take the word in the `rx_valid_o` cycle: there is no `rx_ready`. `rx_data_o` and `rx_bits_o` keep it only until the next frame starts.

**Changing the role**
- Change `role_req_i` only while `tx_valid_i` is low. With a word pending, wait for its `tx_ready_o` first.
- A change requested during a frame takes effect when the frame ends. It is done once `role_ack_o` = `role_req_i`.
- Raise `role_req_i` only when no other master on the bus can start a frame: there is no arbitration.

### One client per role

The role rule assumes one client for both roles. A client that serves only the slave role and always keeps a reply offered cannot follow it, since its `tx_valid_i` is never low when the role has to change.

Such a system can use one client per role and show the port only the `tx_valid_i` of the client selected by `role_ack_o`. `role_ack_o` changes on the same edge on which the port enters the new role, so no word goes out in a frame of the other role; the other client's word is withdrawn without a `tx_ready_o`.

The current RTL works this way and the Leaf SoC's `spi_mux` relies on it, but it is not yet part of the interface contract.

## Master

A word offered to an idle master starts a frame. For example, 2 bits with `sck_div_i` = 0:

```
cycle        0   1   2   3   4   5   6
tx_valid_i   1   1   0   0   0   0   0
tx_ready_o   0   1   0   0   0   0   0
CS#          1   0   0   0   0   1   1
SCK          0   0   1   0   1   0   0
MOSI         -   b1  b1  b0  b0  -   -
rx_valid_o   0   0   0   0   0   0   1
```

- **Data:** the *n* bits sent are `tx_data_i(WIDTH-1 downto WIDTH-n)`. MOSI changes as SCK falls and MISO is sampled as SCK rises.
- **Length:** `CS#` is low for 2·*n*·(`sck_div_i`+1) cycles.
- **Divider:** `sck_div_i` is taken as the frame starts; a change during a frame only affects the next one.
- **Gap:** `CS#` stays high for at least 2 cycles between frames, when the next word is offered during the frame. If the slave needs longer, wait before offering the word.
- **Idle:** MOSI stays driven with leftover bits while `CS#` is high; ignore it.

## Slave

- **Receive:** each frame gives one word, one cycle after the port sees `CS#` rise. A frame longer than `WIDTH` keeps its first `WIDTH` bits.
- **Reply:** offer it by the time the port sees `CS#` fall. It goes out in that frame, followed by zeros after `WIDTH` bits. Every frame takes a reply, even an empty one.
- **Reset:** if reset ends in the middle of a frame, the port stays out of that frame and takes the next one.

### Host timing

The port sees the pins 2 to 3 cycles late, so the host must respect these limits, in `clk_i` cycles:

| Requirement | Cycles |
|-------------|--------|
| SCK high, and SCK low | at least 5 each (SCK ≤ clk/10) |
| `CS#` fall to the first SCK rise | at least 5 |
| `CS#` edge until MISO is driven or released | 3 to 4 |
| `CS#` rise until another slave on the same MISO is selected | at least 4 |

`CS#` must toggle to delimit frames; it cannot be tied low. If the client needs the previous word to prepare its reply, keep `CS#` high for a few more cycles.

## Limitations

- SPI mode 0 and MSB first only.
- One word per frame; no multi-word frames.
- One `CS#`: a master selects a single slave.
- No arbitration between masters: if another master starts a frame while the port is a master, the bus is in contention. A port that becomes a slave during such a frame sits it out.
- No receive backpressure and no status flags: an underrun is only visible as a frame without a `tx_ready_o` pulse.

## Testbench

`tbs/spi_port_tb.vhd` is self-checking. It connects two ports to one modelled bus and checks every word, bit count, timing rule and pad in:

- random master/slave traffic in both directions;
- frames of any length from a software host, with both ports as slaves;
- role changes in the middle of a frame and on its edges, a reset in the middle of a frame, underruns and late replies;
- a master with dividers 0 to 3 (clk/2 to clk/8) against a behavioural slave.

It also checks that `tx_ready_o` and `rx_valid_o` are one-cycle pulses, and that the testbench itself follows the role rule.

Set its generics with `GENERICS`, for example `make sim GENERICS="-gSEED=3 -gNUM_FRAMES=200"`:

| Generic | Default | Meaning |
|---------|---------|---------|
| `SEED` | 1 | random seed |
| `NUM_FRAMES` | 60 | frames in each master/slave phase |
| `HOST_FRAMES` | 30 | frames from the software host |
| `SCK_DIV` | 5 | master SCK half-period in the main phases, at least 5 |
| `WIDTH` | 32 | word size |
| `CNT_BITS` | 7 | width of the bit counts; 7 fits `WIDTH` = 64 |

## Files

```
rtl/spi_port.vhd         top: connects the modules below
rtl/spi_ctrl.vhd         control: role, FSM, master SCK/CS#, pin enables
rtl/spi_trx.vhd          transceiver: shift registers, bit count, tx_ready and rx_valid
rtl/spi_edge.vhd         slave edge detection on the synchronised CS# and SCK
rtl/spi_sync.vhd         two-flip-flop synchronisers for SCK, CS# and MOSI
rtl/spi_pkg.vhd          package: bits_for and the generic defaults
tbs/spi_port_tb.vhd      testbench
tbs/spi_port_tb_pkg.vhd  testbench package: random, wait and formatting routines
synth/synth.tcl          Yosys script; its log, cell count and netlist go to synth/ too
```

## License

MIT
