//! One pass of the main loop and the functions it calls, moved out of
//! main.rs so that other tools (the IDE in tools/ide) run instructions with
//! the same code. main.rs calls `step` in a loop.

use std::io::Write;
use std::process::ExitCode;

use isa::{Cause, DecodeError, Instruction as I};

use crate::error::EmuError;
use crate::machine::{Control, Machine};
use crate::output;

/// What `step` tells the main loop to do next.
pub enum Step {
    /// Go on with the next pass.
    Continue,
    /// Stop with this exit code: the step limit was reached, or writing the
    /// trace failed.
    Exit(ExitCode),
    /// The program ran `halt`.
    Halt,
    /// A double fault stopped the machine.
    DoubleFault,
}

/// One pass of the main loop: checks the step limit, then takes the vblank
/// interrupt or runs one instruction, writes its trace line, counts it toward
/// vblank and moves PC. `on_frame` gets each frame that swapped to the
/// display at vblank, with its number.
pub fn step<W: Write>(
    machine: &mut Machine,
    trace_writer: &mut Option<W>,
    max_steps_countdown: &mut Option<u64>,
    is_min: bool,
    display_frame_counter: &mut u32,
    on_frame: &mut impl FnMut(u32, &[u32; 2400]),
) -> Result<Step, EmuError> {
    // Check step limit
    if let Some(code) = step_limit_reached(machine, max_steps_countdown) {
        return Ok(Step::Exit(code));
    }

    // Take the vblank interrupt, or run one instruction
    let control = if vblank_interrupt_ready(machine)? {
        take_vblank_interrupt(machine)?
    } else {
        let (pc, raw, control) = fetch_and_run(machine, max_steps_countdown, is_min)?;

        // Write trace result, if requested
        if let Some(writer) = trace_writer
            && let Err(e) = output::write_trace_line(writer, machine, pc, raw)
        {
            eprintln!("{e}");
            return Ok(Step::Exit(ExitCode::from(64)));
        }

        tick_vblank(machine, display_frame_counter, on_frame);
        control
    };

    // Handle instruction result
    Ok(match control {
        Control::Next => {
            machine.pc += 4;
            Step::Continue
        }
        Control::Jumped => Step::Continue,
        Control::Halt => Step::Halt,
        Control::DoubleFault => Step::DoubleFault,
    })
}

/// When `--max-steps` is used up, prints the step limit line and the final
/// state, and returns the exit code to stop with. Otherwise returns `None`.
fn step_limit_reached(
    machine: &mut Machine,
    max_steps_countdown: &Option<u64>,
) -> Option<ExitCode> {
    if let Some(cd) = max_steps_countdown
        && *cd == 0
    {
        output::print_step_limit(machine.pc);
        if let Err(err) = output::print_final_state(machine) {
            eprintln!("{err}");
            return Some(ExitCode::from(2));
        }
        return Some(ExitCode::from(3));
    }
    None
}

/// Whether a vblank interrupt is taken now: vblank pending, IE = 1 and in_trap = 0.
pub fn vblank_interrupt_ready(machine: &mut Machine) -> Result<bool, EmuError> {
    let status = machine.reg.read(isa::Sysreg::Status)?;
    Ok(status & 0b11 == 0b01 && machine.mem.handle_vblank())
}

/// Enters the vblank interrupt and clears the pending flag.
fn take_vblank_interrupt(machine: &mut Machine) -> Result<Control, EmuError> {
    let control = machine.trap(Cause::Vblank, false)?;
    machine.mem.reset_vblank();
    Ok(control)
}

/// Counts one step, checks PC, fetches the word at PC and runs it.
/// Returns the PC it ran at, the machine word and what to do next.
fn fetch_and_run(
    machine: &mut Machine,
    max_steps_countdown: &mut Option<u64>,
    is_min: bool,
) -> Result<(u32, u32, Control), EmuError> {
    if let Some(cd) = max_steps_countdown {
        *cd -= 1;
    }

    // Check pc is aligned
    let pc = machine.pc;
    if !pc.is_multiple_of(4) {
        return Err(EmuError::MisalignedRegisterValue {
            what: crate::error::Misaligned::Pc,
            value: machine.pc,
        });
    }

    // Fetch instruction
    let raw = machine.mem.read_u32(pc)?;

    let control = run_decoded(machine, raw, is_min)?;
    Ok((pc, raw, control))
}

/// Decodes `raw` and runs it, or traps or stops as the decode result and
/// `--min` say.
fn run_decoded(machine: &mut Machine, raw: u32, is_min: bool) -> Result<Control, EmuError> {
    // Decode instruction
    let inst = I::decode(raw);

    // Check instruction, run if no problem
    let control = match inst {
        Err(err) => match err {
            DecodeError::Unimpl { .. } => machine.trap(Cause::Unimpl, false)?,
            DecodeError::ReservedSysreg { .. } => machine.trap(Cause::Invalid, false)?,
            DecodeError::UnknownField { field, value } => match field {
                isa::FieldKind::Cause => return Err(EmuError::UnknownCause { value }),
                isa::FieldKind::Special => return Err(EmuError::UnknownSpecial { value }),
                isa::FieldKind::Otype => return Err(EmuError::UnknownOtype { value }),
            },
        },
        Ok(inst) => {
            if inst.is_opt() && is_min && !matches!(inst, I::Fxmul) {
                machine.trap(Cause::Unimpl, false)?
            } else {
                machine.execute(inst)?
            }
        }
    };
    Ok(control)
}

/// Counts one instruction toward vblank; at a vblank, swaps frame buffers and
/// gives the displayed frame to `on_frame` if it swapped.
fn tick_vblank(
    machine: &mut Machine,
    display_frame_counter: &mut u32,
    on_frame: &mut impl FnMut(u32, &[u32; 2400]),
) {
    // Manual simulate vblank
    machine.vblank_counter += 1;
    if machine.vblank_counter >= 84000
        && let Some(frame) = machine.trigger_vblank()
    {
        on_frame(*display_frame_counter, &frame);
        *display_frame_counter += 1;
    }
}
