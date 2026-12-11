import JavaScriptCore
import Testing
@testable import MandroidE

@Suite("API 32 ART compatibility") @MainActor
struct FridaAPI32Tests {
    private func context(_ setup: String = "") throws -> JSContext {
        let context = try #require(JSContext())
        context.evaluateScript(Self.harness + setup)
        #expect(context.exception == nil)
        context.evaluateScript(try FridaJavaTemplate.android12LCompatibility())
        #expect(context.exception == nil)
        return context
    }

    private func expect(_ script: String, in context: JSContext) {
        let value = context.evaluateScript("(function () { " + script + " })()")
        #expect(context.exception == nil, "\(context.exception?.toString() ?? "")")
        #expect(value?.toBool() == true)
    }

    @Test func deoptimizationKeepsBridgeLocksAndRestoresNativeFunctions() throws {
        let context = try context()
        expect("""
        const result = MandroidEApi32.install(Java);
        const wrapper = Java.deoptimizeEverything;
        if (MandroidEApi32.install(Java) !== result || Java.deoptimizeEverything !== wrapper) return false;
        Java.deoptimizeEverything(); Java.deoptimizeEverything();
        return result.deoptimizationEnabledOffset === 336 && result.suspendAll &&
          calls.join(',') === 'suspend,enable,deoptimize,resume,suspend,deoptimize,resume' &&
          api[enableKey] === enable && api[deoptKey] === deoptimize && !locked && !suspended;
        """, in: context)
    }

    @Test(arguments: ["failDeoptimization = true;", "failEnable = true;", "flag = 2;", "failFlagRead = true;"])
    func thrownNativeCallStillResumesThreadsAndRestoresTheBridge(failure: String) throws {
        let context = try context()
        expect("""
        MandroidEApi32.install(Java);
        \(failure)
        try { Java.deoptimizeEverything(); return false; } catch (_) {}
        return calls[0] === 'suspend' && calls[calls.length - 1] === 'resume' &&
          api[enableKey] === enable && api[deoptKey] === deoptimize && !locked && !suspended;
        """, in: context)
    }

    @Test func suspendFailureDoesNotResumeOrLeaveWrapperBusy() throws {
        let context = try context()
        expect("""
        MandroidEApi32.install(Java); failSuspend = true;
        try { Java.deoptimizeEverything(); return false; } catch (_) {}
        if (calls.length !== 0 || suspended || locked || api[enableKey] !== enable || api[deoptKey] !== deoptimize) return false;
        failSuspend = false; Java.deoptimizeEverything();
        return calls.join(',') === 'suspend,enable,deoptimize,resume' && !suspended && !locked;
        """, in: context)
    }

    @Test func rejectsReentryBeforeNestedSuspension() throws {
        let context = try context("reenter = true;")
        expect("""
        MandroidEApi32.install(Java);
        try { Java.deoptimizeEverything(); return false; } catch (e) {
          if (!e.message.includes('reentrant')) return false;
        }
        reenter = false; Java.deoptimizeEverything();
        return calls.join(',') === 'suspend,enable,deoptimize,resume,suspend,deoptimize,resume' &&
          !suspended && !locked && api[enableKey] === enable && api[deoptKey] === deoptimize;
        """, in: context)
    }

    @Test func legacyBridgeRetainsItsVerifiedBehavior() throws {
        let context = try context("Frida.version = '16.7.19'; api[suspendKey] = undefined; api.artThreadList = null;")
        expect("""
        const result = MandroidEApi32.install(Java);
        Java.deoptimizeEverything(); Java.deoptimizeEverything();
        return !result.suspendAll && calls.join(',') === 'enable,deoptimize,deoptimize' && !locked;
        """, in: context)
    }

    @Test(arguments: ["sdk = 31;", "Java.available = false;"])
    func otherRuntimesAreUnchanged(setup: String) throws {
        let context = try context(setup)
        expect("return !MandroidEApi32.install(Java).applied && Java.deoptimizeEverything === original && inspections === 0;", in: context)
    }

    @Test(arguments: [
        "Process.arch = 'x64';", "Process.pointerSize = 4;", "flag = 2;",
        "moduleName = 'other.so';", "api[enableKey] = undefined;",
        "offset = 180;", "hasReturn = false;", "clobberAlias = true;",
        "Frida.version = '17.99.0';", "api[suspendKey] = undefined;", "api[resumeKey] = undefined;",
        "api.artThreadList = null;", "api.artThreadList = ptr(0);", "suspensionModule = 'other.so';"
    ])
    func rejectsUnverifiedLayoutsBeforeMutation(setup: String) throws {
        let context = try context(setup)
        expect("""
        const beforeEnable = api[enableKey];
        try { MandroidEApi32.install(Java); return false; } catch (_) {}
        return Java.deoptimizeEverything === original && api[enableKey] === beforeEnable &&
          api[deoptKey] === deoptimize && calls.length === 0;
        """, in: context)
    }

    @Test(arguments: [false, true]) func packagedTemplateRunsDeoptimizationOnMainThread(legacy: Bool) throws {
        let context = try context("Frida.version = '\(legacy ? "16.7.19" : "17.31.1")'; Java.perform = callback => callback(); Java.scheduleOnMainThread = callback => callback();")
        context.evaluateScript(try FridaJavaTemplate.android12L(legacy: legacy))
        #expect(context.exception == nil, "\(context.exception?.toString() ?? "")")
        #expect(context.evaluateScript("calls.join(',')")?.toString() == (legacy ? "enable,deoptimize" : "suspend,enable,deoptimize,resume"))
    }

    private static let harness = """
    var sdk = 32, flag = 0, offset = 336, moduleName = 'libart.so';
    var hasReturn = true, clobberAlias = false, inspections = 0;
    var locked = false, suspended = false, failDeoptimization = false, failEnable = false;
    var failFlagRead = false, failSuspend = false, reenter = false, suspensionModule = 'libart.so', calls = [];
    const Frida = {version: '17.31.1'};
    const Memory = {allocUtf8String(value) { return value; }};
    const enableKey = 'art::Instrumentation::EnableDeoptimization';
    const deoptKey = 'art::Instrumentation::DeoptimizeEverything';
    const suspendKey = 'art::ThreadList::SuspendAll';
    const resumeKey = 'art::ThreadList::ResumeAll';
    class Pointer {
      constructor(value) { this.value = value; }
      add(n) { return new Pointer(this.value + n); }
      equals(other) { return this.value === other.value; }
      compare(other) { return Math.sign(this.value - other.value); }
      isNull() { return this.value === 0; }
      readU8() { if (this.value !== 0x2000 + 336 || failFlagRead) throw Error('wrong offset'); return flag; }
      toString() { return '0x' + this.value.toString(16); }
    }
    function ptr(value) { return new Pointer(Number(value)); }
    const Process = {
      arch: 'arm64', pointerSize: 8,
      getModuleByName() { inspections++; return {base: ptr(0x1000), size: 0x1000}; },
      findModuleByAddress(pc) { return {name: pc.value === 0x1000 ? moduleName : suspensionModule}; }
    };
    const reg = (value, access) => ({type: 'reg', value, access});
    const mem = () => ({type: 'mem', value: {base: 'x22', disp: offset}, access: 'r'});
    const Instruction = { parse(pc) {
      const index = (pc.value - 0x1000) / 4;
      const sequence = [
        {mnemonic: 'mov', operands: [reg('x22', 'w'), reg('x0', 'r')]},
        {mnemonic: clobberAlias ? 'add' : 'nop', operands: clobberAlias ? [reg('x22', 'w'), reg('x1', 'r')] : []},
        {mnemonic: 'ldrb', operands: [reg('w8', 'w'), mem()]},
        {mnemonic: 'strb', operands: [reg('w8', 'r'), mem()]},
        {mnemonic: hasReturn ? 'ret' : 'nop', operands: []}
      ];
      return {...(sequence[index] || {mnemonic: 'nop', operands: []}), next: pc.add(4)};
    }};
    function requireLocks() {
      if (!locked || (Frida.version === '17.31.1' && !suspended)) throw Error('missing ART lock');
    }
    function enable() { requireLocks(); calls.push('enable'); if (failEnable) throw Error('enable failure'); flag = 1; }
    enable.toString = () => '0x1000';
    function deoptimize() {
      requireLocks(); calls.push('deoptimize');
      if (failDeoptimization) throw Error('native failure');
      if (reenter) Java.deoptimizeEverything();
    }
    function suspendAll(list, cause, longSuspend) {
      if (!locked || suspended || !list.equals(api.artThreadList) || typeof cause !== 'string' || longSuspend !== 0) throw Error('invalid SuspendAll');
      if (failSuspend) throw Error('suspend failure');
      suspended = true; calls.push('suspend');
    }
    suspendAll.toString = () => '0x1100';
    function resumeAll(list) {
      if (!locked || !suspended || !list.equals(api.artThreadList)) throw Error('invalid ResumeAll');
      suspended = false; calls.push('resume');
    }
    resumeAll.toString = () => '0x1200';
    const api = {artInstrumentation: ptr(0x2000), artThreadList: ptr(0x4000),
      [enableKey]: enable, [deoptKey]: deoptimize, [suspendKey]: suspendAll, [resumeKey]: resumeAll};
    function original() {
      locked = true;
      try {
        if (api[enableKey] !== undefined) throw Error('Unable to determine Instrumentation field offsets');
        return api[deoptKey](api.artInstrumentation, ptr(0x3000));
      } finally { locked = false; }
    }
    const Java = {available: true, api, deoptimizeEverything: original,
      use() { return {SDK_INT: {value: sdk}}; }};
    """
}
