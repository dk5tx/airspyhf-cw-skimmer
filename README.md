# airspyhf-cw-skimmer

Installer, launcher and calibration tools for running a CW skimmer on Linux with an
**Airspy HF+** and [OpenSkimmer](https://github.com/khkremer/OpenSkimmer) (by K5KHK).

This is an unofficial add-on. It is not affiliated with OpenSkimmer, the Reverse Beacon
Network or Airspy. OpenSkimmer is downloaded from its own repository during installation;
nothing of it is redistributed here.

## What it does

- **One-shot installer** for Debian / Ubuntu / Linux Mint: apt packages, the SoapySDR plugin
  for the HF+ (built in a temporary directory), OpenSkimmer in a virtualenv, callsign databases.
  Everything lives in one folder, `~/bin/airspyhf-cw-skimmer`; only the links `skim` and `skim-cal`
  are placed in `~/bin`. Nothing else is left in your home directory.
- **`skim BAND [RECEIVER] [normal|contest] [cq]`**: starts OpenSkimmer with the right center
  frequency, sample rate, evaluation range and clock correction for that band and receiver.
- **Two band presets**: *normal* decodes only the CW segment, *contest* adds a bit more
  (e.g. the SSB part of 160/80 m in a CW contest) but leaves out the usual digimode windows.
  On 2 m both stop at 144.150 MHz. All windows are in a plain text file you can edit.
- **CQ spots only** (`cq`): leaves out the DE spots of stations that answer a CQ or call
  someone else. This needs a small patch to OpenSkimmer (option `--cq-only`), which the
  installer and `skim update` apply.
- **Several receivers, each with its own clock correction.** The HF+ has no clock
  correction in the SoapySDR plugin, so `skim` applies `-ppm * center` as a frequency offset.
- **`skim-cal RECEIVER`**: measures a receiver's clock error automatically from WWV (10 MHz)
  and RWM (9996 kHz) and stores it. Needs only an antenna that hears 10 MHz.
- **Receiver detection by serial number**: with a single HF+ attached you do not even have
  to name it.

## How it fits together

Signal chain. On HF the antenna goes straight into the receiver. On 2 m a bandpass filter
(strong radio and TV transmitters) and a preamplifier come first.

```mermaid
flowchart LR
    R["Airspy HF+<br/>192 kS/s I/Q"]
    PC["Linux Mint PC<br/>OpenSkimmer"]

    subgraph HF["HF: 10 / 15 / 20 m"]
        A1["Antenna<br/>vertical, dipole,<br/>3 to 5 el. Yagi"]
    end
    subgraph VHF["2 m"]
        direction LR
        A2["Antenna<br/>dipole or<br/>4 el. Yagi"] --> F["Bandpass filter<br/>(strong radio and<br/>TV transmitters)"] --> P["Preamplifier<br/>DK4YJ / DL6MFI"]
    end

    A1 -->|"coax"| R
    P -->|coax| R
    R -->|USB| PC
```

Software and signals. `skim` reads the band, receiver and callsign settings and starts
OpenSkimmer. `skim-cal` stores the clock error of each receiver. Spots leave OpenSkimmer as a
telnet DX cluster (port 7300) and can be passed on to the RBN with the RBN Aggregator; the
waterfall is served on port 7380.

```mermaid
flowchart LR
    HF["Airspy HF+"] -->|"USB: I/Q"| LIB

    subgraph PC["Linux Mint PC"]
        direction TB
        LIB["libairspyhf +<br/>SoapyAirspyHF<br/>(SoapySDR)"]
        OS["OpenSkimmer<br/>FFT channelizer<br/>CW decoder<br/>MASTER.SCP / patt3ch.lst"]
        CONF[("skim.d/<br/>bands.conf<br/>devices.conf<br/>skim.conf")]
        SKIM["skim<br/>launcher"]
        CAL["skim-cal"]
        LIB --> OS
        CONF --> SKIM -->|"center, rate, range,<br/>ppm offset, callsign"| OS
        CAL -->|"ppm per receiver"| CONF
    end

    OS -->|"telnet :7300 (spots)"| AGG["RBN Aggregator"] -->|"HTTP POST"| RBN(("Reverse Beacon<br/>Network"))
    OS -->|"http :7380"| WF["Waterfall<br/>in browser"]
    WWV["WWV 10000 kHz<br/>RWM 9996 kHz"] -.->|"carrier lines,<br/>calibration only"| HF
```

## Requirements

- Linux Mint 22 / Ubuntu 24.04 or similar (Python 3.9+), sudo rights for the installation
- An Airspy HF+ (Discovery or Dual) and an antenna
- Internet access for the installation (apt, GitHub)

## Install

1. **Attach the receiver(s) first.** The installer enters the serial numbers of the attached
   HF+ units into `devices.conf`. A unit plugged in later is added with `skim add NAME`.
2. Clone and run (not into `~/bin/airspyhf-cw-skimmer`, see below):

```sh
git clone https://github.com/dk5tx/airspyhf-cw-skimmer.git ~/git/airspyhf-cw-skimmer
cd ~/git/airspyhf-cw-skimmer
SKIM_CALL=YOURCALL bash install.sh
```

   `sudo` is needed for the apt packages. The SoapyAirspyHF plugin and OpenSkimmer are built
   on the machine, which takes a few minutes and needs internet access.
3. **Callsign.** Without `SKIM_CALL` the installer writes `MY_CALL=N0CALL` into `skim.conf`,
   and `skim` then stops with "no callsign set". Change it later in
   `~/bin/airspyhf-cw-skimmer/skim.d/skim.conf`. A callsign per receiver can be put in
   `devices.conf` (4th column); it takes precedence.
   The same file takes `OP_NAME` (your first name), `GRID` (locator) and `QTH` (place). They
   appear in the telnet greeting ("operated by Ulf, DE1BCC in Detmold (JO41JW)") and are
   meant to be right for the site you are at: export `SKIM_GRID` and `SKIM_QTH` to override
   them for one run.
4. **Log out and in once** (membership of the `plugdev` group), and unplug and re-plug the
   receiver (udev rule).
5. **Calibrate each receiver once**, see [Calibration](#calibration).

The clone is only the source. The installer copies everything to
`~/bin/airspyhf-cw-skimmer` and refuses to run from inside that folder.
Without a checkout, `tools/make-standalone.sh` builds a single self-extracting file (`dist/`).

`bash install.sh --files-only` refreshes only the scripts and defaults (no apt, no build).
Existing settings are never overwritten; new defaults appear as `*.new` next to them.
An older flat layout (`~/bin/openskimmer`, `~/bin/skim.d`) is moved into the folder automatically.

## Update

The clone is only the source; the installation lives in `~/bin/airspyhf-cw-skimmer`. To get a
new version of this repository:

```sh
cd ~/git/airspyhf-cw-skimmer
git pull
bash install.sh --files-only      # refresh the scripts, keep your settings
```

Your settings (`skim.d/skim.conf`, `devices.conf`, `bands.conf`) and the clock calibration are
never overwritten. New defaults appear as `*.new` next to them. You can delete the clone at any
time and clone it again later; the installation keeps working without it.
`skim update` is different: it updates OpenSkimmer, MASTER.SCP and patt3ch.lst, not this repository.
It also re-applies the two local changes to OpenSkimmer (`patch_soapy.py` and `cq-only.patch`
from `skim.d/`). If a new OpenSkimmer version no longer accepts `cq-only.patch`, `skim update`
says so, and `skim ... cq` stops with a message until the patch is adapted.

## Use

```sh
skim list                    # attached and known receivers, bands
skim add rx1                 # register the attached receiver under a name
skim-cal rx1                 # measure its clock error once (about a minute)
skim 40m rx1                 # CW segment of 40 m
skim 20m rx1 contest         # contest window
skim 20m rx1 contest cq      # only CQ spots, no DE spots
skim 40m rx1 --workers process   # options after the first "-" go to openskimmer
skim update                  # update OpenSkimmer, MASTER.SCP and patt3ch.lst
```

Every spot is marked `CQ` (the station is calling CQ) or `DE` (it identified itself while
answering someone or calling another station). With `cq` only the `CQ` spots reach telnet, the
console and the waterfall. The RBN Aggregator holds back `DE` spots anyway, so nothing is lost for
an RBN feed.

Spots are served as a telnet DX cluster on port 7300 (`telnet localhost 7300`); the
waterfall is at `http://localhost:7380`. Two receivers can run side by side if the second gets
its own ports: `skim 2m rx2 --telnet-port 7301 --web-port 7390`.

Optional short forms `skim-40m rx1`, `skim-2m rx2 contest`, ... are created by
`bash install.sh --band-links`.

### Settings (`~/bin/airspyhf-cw-skimmer/skim.d/`)

| File | Purpose |
|---|---|
| `skim.conf` | your callsign (`MY_CALL`), name, locator and QTH, and the channel limit |
| `devices.conf` | receivers: name, serial number, clock error (ppm), optional callsign |
| `bands.conf` | center frequency, sample rate, range and digimode exclusions per band and mode |

## Calibration

Every HF+ has its own reference-clock error (typically a few ppm). The SoapySDR plugin cannot
correct it, so on 40 m a 3 ppm error already shifts all frequencies by about 20 Hz, which
matters for the spots. `skim-cal` measures the error from two time-signal stations:

- **WWV** (Fort Collins) on 10 000 kHz and **RWM** (Moscow) on 9 996 kHz. Both carriers are
  stable to far better than 0.01 ppm. The recording is centered on 10 002 kHz at 192 kS/s, so the
  carriers appear at -2000 Hz (WWV) and -6000 Hz (RWM). The distance of the measured lines from
  these nominal positions gives the shift `d` in Hz, and `ppm = d / 10.002`.
- Both stations are evaluated together. The estimate is the shift at which the *weaker* of the
  two lines is strongest. That is robust against a fixed interferer that happens to sit near
  one of the two frequencies. If only one station is usable and a second line is less than 6 dB
  weaker, the result is rejected as ambiguous instead of being guessed.
- RWM sends a steady, unmodulated carrier only in minutes :00-:07 and :30-:37 of each hour
  (UTC and local time share the minutes). In the other minutes it keys the carrier with 1 Hz or
  10 Hz pulses, which spreads the line into a comb and makes a bad reference. `skim-cal` uses RWM
  only inside such a window: it records at once if the minute is right, waits up to 3 minutes for
  the next window, and otherwise measures with WWV alone and says so. `--wait` waits for the
  next window (up to 30 minutes) and then uses both stations; `--now` measures at once with
  both stations whatever RWM sends (less reliable); `--wwv-only` ignores RWM.
- The result is written to `devices.conf` and appended to `cal.log`. `skim` converts it to a
  frequency offset (`-ppm * center / 1e6`, rounded to Hz) for the band in use.

**You need usable reception on 10 MHz at least once per receiver.** Any antenna that hears
WWV or RWM is enough. It does not have to be the antenna you skim with, and one calibration
holds as long as you use the same receiver (it ages slowly; repeat it now and then, and after
big temperature changes). 10 MHz is best in the evening and at night. If the antenna cannot hear
it, calibrate at home and carry the value along: the number belongs to the receiver, not to the
antenna.

```sh
skim-cal rx1             # about a minute (WWV only, or both if RWM's carrier is on)
skim-cal rx1 --wait      # wait for RWM's steady carrier, then use both stations
```

Without a stored value `skim` warns and uses 0 ppm. Stop a running skimmer first; two programs
cannot share one receiver. `devices.conf` is not part of this repository, so a freshly
installed machine always has to measure again, even for a receiver you already calibrated
elsewhere. You can also copy the file or the single ppm value over.

Error messages: `no usable WWV signal` means the antenna, the time of day or the band is
at fault. `WWV line is ambiguous` means a second line is almost as strong; try again at another time,
or with a better antenna. A warning that RWM and WWV disagree points to a poor signal, most often
an RWM that was not sending its steady carrier (see above); repeat with `--wait` or use `--wwv-only`.

## Notes on the windows

- The HF+ is flat to about +-62 kHz around the center at 192 kS/s and about -136 ... +140 kHz
  at 384 kS/s (measured with one unit). All presets use 192 kS/s: with 384 kS/s the
  waterfall page did not work well and FT8 signals showed up in the CW part. 384 kS/s
  still works if you set it in `bands.conf` for a wider window.
- If a window contains many strong SSB or FT8 signals, OpenSkimmer runs out of decoder
  channels (`signal tracker is FULL`). That is why the ranges are limited to CW segments.
- **The band edges are written from memory** (IARU Region 1 band plan, WSJT-X defaults).
  Please check them and adapt `bands.conf` to your region.
- On 2 m the HF+ needs help against strong broadcast and TV transmitters, typically a
  bandpass filter and a preamplifier in front of it.

## Feeding the Reverse Beacon Network

Not part of this repository. OpenSkimmer prints spots in the CW Skimmer format, which the
RBN Aggregator accepts; see the OpenSkimmer documentation (`docs/aggregator-on-linux.md`).
Check the quality of your spots before you upload anything, and ask the RBN team about their
requirements for new skimmers.

## Tests

```sh
bash tests/run.sh      # needs bash, python3 and numpy; no hardware, network or sudo
```

The tests cover the launcher (with a fake `SoapySDRUtil` and `openskimmer`), the installer's
file handling, the `soapy.py` patch and the calibration estimator (synthetic I/Q data).

## Status

The launcher, the calibration and the installer have been used with Airspy HF+ units on
Linux Mint 22.3 (the installer on one machine so far, including the apt and build steps).
Other distributions and the standalone installer are less tested. Please report problems as issues.

## License

GPL-3.0-or-later, see `LICENSE`. OpenSkimmer, SoapySDR and the Airspy libraries have their
own licenses.
