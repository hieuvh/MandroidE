// MandroidE API 32 ARM64 compatibility: Frida 16.7.19's Java and bridge 7.1.0.
// Source and validation: docs/frida-api32-compatibility.md and docs/frida-api32-deoptimization.md.
// This changes only the selected agent's Java.deoptimizeEverything() wrapper.
(function (global) {
  'use strict';
  const installed = new WeakMap();
  function findOffset(api) {
    const enable = api['art::Instrumentation::EnableDeoptimization'];
    const module = Process.getModuleByName('libart.so');
    let pc = ptr(enable.toString());
    if (Process.findModuleByAddress(pc)?.name !== 'libart.so') {
      throw new Error('MandroidE: EnableDeoptimization is outside libart.so');
    }
    const aliases = new Set(['x0']);
    let loaded = false, stored = false, returned = false;
    for (let count = 0; count < 256; count++) {
      if (pc.compare(module.base) < 0 || pc.compare(module.base.add(module.size)) >= 0) break;
      const instruction = Instruction.parse(pc);
      const operands = instruction.operands;
      const movedAlias = instruction.mnemonic === 'mov' && operands[0]?.type === 'reg' &&
        operands[1]?.type === 'reg' && aliases.has(operands[1].value);
      const memory = operands.find(operand => operand.type === 'mem');
      if (memory && aliases.has(memory.value.base) && memory.value.disp === 336) {
        if (instruction.mnemonic === 'ldrb') loaded = true;
        if (instruction.mnemonic === 'strb') stored = true;
      }
      // Discard aliases on register writes and ABI caller-saved clobbers.
      for (const operand of operands) {
        if (operand.type === 'reg' && operand.access?.includes('w')) aliases.delete(operand.value.replace(/^w/, 'x'));
      }
      if (movedAlias) aliases.add(operands[0].value);
      if (instruction.mnemonic === 'bl' || instruction.mnemonic === 'blr') {
        for (let register = 0; register <= 18; register++) aliases.delete('x' + register);
      }
      if (instruction.mnemonic === 'ret') { returned = true; break; }
      pc = instruction.next;
    }
    if (!returned || !loaded || !stored) throw new Error('MandroidE: unrecognized API 32 Instrumentation layout; no patch applied');
    const flag = api.artInstrumentation.add(336).readU8();
    if (flag !== 0 && flag !== 1) throw new Error('MandroidE: invalid deoptimization flag; no patch applied');
    return 336;
  }
  function install(Java) {
    if (installed.has(Java)) return installed.get(Java);
    if (!Java.available || Java.use('android.os.Build$VERSION').SDK_INT.value !== 32) return { applied: false };
    if (Process.arch !== 'arm64' || Process.pointerSize !== 8) throw new Error('MandroidE: API 32 compatibility is verified for ARM64 only');
    // A newer bridge may supply its own SuspendAll. Do not nest an unverified lock.
    const suspendThreads = Frida.version === '17.31.1';
    if (!suspendThreads && Frida.version !== '16.7.19') throw new Error('MandroidE: API 32 template requires verified Frida 17.31.1 or 16.7.19');
    const api = Java.api;
    const enable = api['art::Instrumentation::EnableDeoptimization'];
    const deoptimize = api['art::Instrumentation::DeoptimizeEverything'];
    if (typeof enable !== 'function' || typeof deoptimize !== 'function' ||
        !api.artInstrumentation || typeof Java.deoptimizeEverything !== 'function') {
      throw new Error('MandroidE: unsupported Frida ART interface; no patch applied');
    }
    const suspendAll = api['art::ThreadList::SuspendAll'];
    const resumeAll = api['art::ThreadList::ResumeAll'];
    const threadList = api.artThreadList;
    if (suspendThreads) {
      if (typeof suspendAll !== 'function' || typeof resumeAll !== 'function' || !threadList || threadList.isNull()) {
        throw new Error('MandroidE: unsupported ART suspension interface; no patch applied');
      }
      for (const fn of [suspendAll, resumeAll]) {
        if (Process.findModuleByAddress(ptr(fn.toString()))?.name !== 'libart.so') {
          throw new Error('MandroidE: ART suspension function is outside libart.so; no patch applied');
        }
      }
    }
    const cause = suspendThreads ? Memory.allocUtf8String('mandroide-api32-deoptimization') : null;
    const offset = findOffset(api);
    const original = Java.deoptimizeEverything;
    let deoptimizing = false;
    Java.deoptimizeEverything = function () {
      if (deoptimizing) throw new Error('MandroidE: reentrant API 32 deoptimization');
      deoptimizing = true;
      // The bridge owns VM access and withRunnableArtThread(). ART 12L's
      // UpdateStubs/InstrumentationInstallStack additionally requires exclusive
      // mutator ownership: stop Java threads before touching their live stacks.
      try {
        api['art::Instrumentation::EnableDeoptimization'] = undefined;
        api['art::Instrumentation::DeoptimizeEverything'] = function (instrumentation, key) {
          if (!instrumentation.equals(api.artInstrumentation)) throw new Error('MandroidE: Instrumentation identity changed');
          if (suspendThreads) suspendAll(threadList, cause, 0);
          try {
            const state = instrumentation.add(offset).readU8();
            if (state !== 0 && state !== 1) throw new Error('MandroidE: invalid deoptimization flag');
            if (state === 0) enable(instrumentation);
            return deoptimize(instrumentation, key);
          } finally {
            if (suspendThreads) resumeAll(threadList);
          }
        };
        return original.call(Java);
      }
      finally {
        api['art::Instrumentation::EnableDeoptimization'] = enable;
        api['art::Instrumentation::DeoptimizeEverything'] = deoptimize;
        deoptimizing = false;
      }
    };
    const evidence = { applied: true, api: 32, architecture: Process.arch, deoptimizationEnabledOffset: offset, suspendAll: suspendThreads, fridaVersion: Frida.version };
    installed.set(Java, evidence);
    return evidence;
  }
  global.MandroidEApi32 = Object.freeze({ install });
})(globalThis);
