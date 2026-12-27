// The port (docs/PROTOCOL.md section 4): the launch arguments onto the core hooks, and the signposts.
import { useEffect, useSyncExternalStore } from 'react';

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
    if (HELLO) return { launch };
    const lab = openLab(LabPort.prepare(launch.reset));
    // The stall has to block the UI thread, which JavaScript cannot reach: the module runs it (LabPort.stall). The two
    // other controls are the core's.
    if (launch.control === 'stall') LabPort.stall();
    else lab.setControl(launch.control);
    // Typing is drawn by the system, so the module holds that back and stamps it (LabPort's Typing.swift).
    LabPort.typing(launch.control === 'input-delay');
    return { launch, lab };
  } catch (error) {
    console.error(`lab: ${String(error)}`);
    return { launch, failure: String(error) };
  }
}

/** The core's thumbnail file, resolved off the JavaScript thread by the module (Thumbs.swift). */
export const thumbPath = (id: string, px: number): Promise<string> => LabPort.thumbPath(id, px);

/** The floor twin (PROTOCOL.md section 1), set by build.sh: the shell, no core. */
export const HELLO = process.env.EXPO_PUBLIC_LAB_HELLO === '1';

/** Opened once, at launch. */
export const port: Opened = open();

let reactions = 0;
const listeners = new Set<() => void>();
const subscribe = (listener: () => void) => {
  listeners.add(listener);
  return () => void listeners.delete(listener);
};

/** The reaction to an input: held back by the input-delay control, then counted for `PresentedSignal`. */
export function react(reaction?: () => void) {
  port.lab?.inputDelay();
  reaction?.();
  reactions += 1;
  listeners.forEach((listener) => listener());
}

/**
 * `lab.presented`, mounted once at the root: the count changes in the same batch as the reaction's own state, so its effect
 * runs after the commit that holds the reaction, and the module stamps the next frame.
 */
export function PresentedSignal() {
  const count = useSyncExternalStore(subscribe, () => reactions);
  useEffect(() => {
    if (count > 0) LabPort.presented();
  }, [count]);
  return null;
}

/** A shake, or Cmd-K on a hardware keyboard: React Native has neither. Returns the way to stop listening. */
export function onPortEvent(event: 'onShake' | 'onSearchKey', listener: () => void): () => void {
  LabPort.listenKeys();
  const subscription = LabPort.addListener(event, listener);
  return () => subscription.remove();
}

/** A line in the system log and on standard error. */
export const log = (message: string) => LabPort.log(message);

/** `lab.ready` for the screen on show. A lab that failed to open shows no content, so it signals nothing. */
export function ready(screen: LabScreen) {
  if (port.lab || HELLO) LabPort.ready(screen);
}
