// export const edd: (a: number, b: number) => number;
export const open: (port: string, baudrate: number) => number;
export const write: (buf: number[]) => number;
export const read: () => string;
export const close: () => number;
export const shellExec: (cmdString: string) => number;