// shim.mjs — the minimal WASI shim of the training-mode engine (from step 2,
// wasm/web/wasi-shim.mjs). Loaded by web/engine/worker.mjs only.
// The smallest WASI (preview 1) the engine's reactor needs in a browser: no
// files, no arguments, no environment; clocks from performance.now() and
// Date.now(); stdout and stderr to the console. Every other call answers
// ENOSYS. No dependency, so nothing is fetched from a CDN (ADR 0001).

const ESUCCESS = 0;
const EBADF = 8;
const ENOSYS = 52;
const ESPIPE = 70;

export class WasiExit extends Error {
  constructor(code) {
    super(`proc_exit(${code})`);
    this.code = code;
  }
}

export function makeWasi(log = (fd, line) => (fd === 2 ? console.error : console.log)(line)) {
  let memory = null;
  const view = () => new DataView(memory.buffer);
  const pending = { 1: "", 2: "" };
  // one streaming decoder per stream, so a character split across writes survives
  const decoders = { 1: new TextDecoder(), 2: new TextDecoder() };

  const imports = {
    args_sizes_get(argc, size) {
      view().setUint32(argc, 0, true);
      view().setUint32(size, 0, true);
      return ESUCCESS;
    },
    args_get: () => ESUCCESS,
    environ_sizes_get(count, size) {
      view().setUint32(count, 0, true);
      view().setUint32(size, 0, true);
      return ESUCCESS;
    },
    environ_get: () => ESUCCESS,
    clock_time_get(id, _precision, out) {
      // 0 realtime, 1 monotonic, 2 and 3 CPU time (taken as monotonic)
      const ms = id === 0 ? Date.now() : performance.now();
      view().setBigUint64(out, BigInt(Math.round(ms * 1e6)), true);
      return ESUCCESS;
    },
    fd_write(fd, iovs, iovsLen, written) {
      if (fd !== 1 && fd !== 2) return EBADF;
      const v = view();
      let n = 0;
      let text = "";
      for (let i = 0; i < iovsLen; i++) {
        const ptr = v.getUint32(iovs + 8 * i, true);
        const len = v.getUint32(iovs + 8 * i + 4, true);
        text += decoders[fd].decode(new Uint8Array(memory.buffer, ptr, len), { stream: true });
        n += len;
      }
      const lines = (pending[fd] + text).split("\n");
      pending[fd] = lines.pop();
      for (const line of lines) log(fd, line);
      v.setUint32(written, n, true);
      return ESUCCESS;
    },
    fd_fdstat_get(fd, out) {
      if (fd > 2) return EBADF;
      const v = view();
      for (let i = 0; i < 24; i++) v.setUint8(out + i, 0);
      v.setUint8(out, 2); // a character device
      return ESUCCESS;
    },
    fd_fdstat_set_flags: () => ESUCCESS,
    fd_prestat_get: () => EBADF, // no preopened directories
    fd_close: () => ESUCCESS,
    fd_seek: () => ESPIPE,
    proc_exit(code) {
      throw new WasiExit(code);
    },
  };

  const wasiImport = new Proxy(imports, {
    get: (target, name) => (name in target ? target[name] : () => ENOSYS),
  });

  return {
    wasiImport,
    setMemory(m) {
      memory = m;
    },
  };
}
