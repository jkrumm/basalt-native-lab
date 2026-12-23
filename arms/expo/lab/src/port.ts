// The port (docs/PROTOCOL.md section 4): the launch arguments onto the core hooks, and the signposts.
import LabPort from '../modules/lab-port';
import { openLab, type Lab } from './core';
import { parseLaunch, type LabScreen, type Launch } from './launch';

interface Opened {
  launch: Launch;
  lab?: Lab;
  failure?: string;
}

function open(): Opened {
  let launch: Launch = { reset: false };
  try {
    launch = parseLaunch(LabPort.arguments());
    const lab = openLab(LabPort.prepare(launch.reset));
    // The stall has to block the UI thread, which JavaScript cannot reach: the module runs it (LabPort.stall). The two
    // other controls are the core's.
    if (launch.control === 'stall') LabPort.stall();
    else lab.setControl(launch.control);
    return { launch, lab };
  } catch (error) {
    console.error(`lab: ${String(error)}`);
    return { launch, failure: String(error) };
  }
}

/** Opened once, at launch. */
export const port: Opened = open();

/** The reaction to an input: held back by the input-delay control, then signposted on the frame that shows it. */
export function react(reaction?: () => void) {
  port.lab?.inputDelay();
  reaction?.();
  LabPort.presented();
}

/** `lab.ready` for the screen on show. A lab that failed to open shows no content, so it signals nothing. */
export function ready(screen: LabScreen) {
  if (port.lab) LabPort.ready(screen);
}
