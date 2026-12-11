# Digital Alarm Clock (Verilog)

A 24-hour alarm clock with keypad entry and LCD digit outputs, running from a 256 Hz clock.

## Features
- Set the current time and the alarm time using keys 0 to 9
- FSM controller with a timeout for incomplete key entry
- HH:MM counter with 23:59 to 00:00 rollover
- ASCII digit outputs for an LCD
- Fast-watch mode (one minute per second) for quick simulation
- Alarm stays silent until it has been set

## Modules
| Module | Function |
|---|---|
| `timegen` | One-second and one-minute pulses |
| `fsm` | Alarm controller |
| `keyreg` | Shift register for key entry |
| `counter` | Current time |
| `alarm_reg` | Alarm time |
| `lcd_driver` | Selects and encodes one digit |
| `alarm_clock` | Top module |

## Verification
- Self-checking testbench with a reference model
- Immediate assertions
- Functional coverage of 8 scenarios using counters
- Every minute of a full day checked

Tool: Icarus Verilog 12.0

```
iverilog -g2012 design.sv testbench.sv -o clock.out
vvp clock.out
```

Result: 1458 checks, 0 errors, 0 assertion failures, 100% of the defined scenarios covered.

![Simulation log](log.png)

![Waveform](waveform.png)

## Limitations and future work
- Invalid entries such as 29:75 are not rejected yet
- Not yet synthesized or tested on an FPGA board

## EDA Playground
https://edaplayground.com/x/LGif
