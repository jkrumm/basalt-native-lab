// The port's launch arguments (docs/PROTOCOL.md section 4). Pure, so it is tested without the app.
export const SCREENS = ['photos', 'board', 'reader', 'theme', 'due'] as const;
export type LabScreen = (typeof SCREENS)[number];

export const CONTROLS = ['stall', 'ballast', 'input-delay'] as const;
export type LabControl = (typeof CONTROLS)[number];

export interface Launch {
  reset: boolean;
  goto?: LabScreen;
  control?: LabControl;
}

/** `--flag value` and `--flag=value` both count; anything else on the command line is the system's. */
export function parseLaunch(args: readonly string[]): Launch {
  const launch: Launch = { reset: false };
  const rest = [...args];
  while (rest.length > 0) {
    const [flag, inline] = rest.shift()!.split(/=(.*)/s);
    const value = () => {
      const found = inline ?? rest.shift();
      if (found === undefined) throw new Error(`${flag} needs a value`);
      return found;
    };
    if (flag === '--lab-reset') {
      launch.reset = true;
    } else if (flag === '--lab-goto') {
      if (launch.goto) throw new Error('--lab-goto given twice');
      launch.goto = known(flag, value(), SCREENS);
    } else if (flag === '--lab-control') {
      if (launch.control) throw new Error('--lab-control given twice');
      launch.control = known(flag, value(), CONTROLS);
    }
  }
  return launch;
}

function known<T extends string>(flag: string, name: string, all: readonly T[]): T {
  const found = all.find((one) => one === name);
  if (!found) throw new Error(`${flag}: unknown value ${name} (${all.join(', ')})`);
  return found;
}
