import Foundation
import JavaScriptCore
import Testing
@testable import MandroidCore

@Suite("Capture policy preserves other restrictions") @MainActor
struct CapturePolicyAgentTests {
    @Test(arguments: [31, 32, 33, 34]) func surfaceCreationHandlesInlinedPolicyAndForwardsArguments(api: Int) throws {
        let context = try fixture(api: api)
        let value = context.evaluateScript("invoke(create, animator, 7)")!
        #expect(value.forProperty("secure")?.toBool() == false)
        #expect(value.forProperty("argument")?.toInt32() == 7)
        #expect(context.evaluateScript("window.mAttrs.value.flags.value")?.toInt32() == 0x2000)
    }

    @Test(arguments: [31, 32, 33, 34]) func devicePolicyStillProtectsCreationAndUpdates(api: Int) throws {
        let context = try fixture(api: api)
        context.evaluateScript("window.devicePolicy = true")
        #expect(context.evaluateScript("invoke(create, animator, 7).secure")?.toBool() == true)
        #expect(context.evaluateScript("invoke(update, animator, true)")?.toBool() == true)
        context.evaluateScript("window.devicePolicy = false")
        #expect(context.evaluateScript("invoke(update, animator, true)")?.toBool() == false)
        #expect(context.evaluateScript("window.mAttrs.value.flags.value")?.toInt32() == 0x2000)
    }

    @Test(arguments: [31, 32, 33, 34]) func restoresWindowFlagsWhenSurfaceCreationThrows(api: Int) throws {
        let context = try fixture(api: api)
        context.evaluateScript("window.fail = true; try { invoke(create, animator, 7); } catch (error) {}")
        #expect(context.evaluateScript("window.mAttrs.value.flags.value")?.toInt32() == 0x2000)
    }

    @Test func newerAndroidUsesOriginalPolicyWithoutLegacySurfaceHooks() throws {
        let context = try fixture(api: 35)
        #expect(context.evaluateScript("invoke(secure, window)")?.toBool() == false)
        context.evaluateScript("window.devicePolicy = true")
        #expect(context.evaluateScript("invoke(secure, window)")?.toBool() == true)
        #expect(context.evaluateScript("used.indexOf('com.android.server.wm.WindowStateAnimator')")?.toInt32() == -1)
    }

    private func fixture(api: Int) throws -> JSContext {
        let context = JSContext()!
        context.evaluateScript("""
        var used = [], messages = [];
        var console = { log: function (value) { messages.push(value); } };
        function method(body) {
          var result = { call: function (receiver) { return body.apply(receiver, Array.prototype.slice.call(arguments, 1)); } };
          result.overload = function () { return result; };
          result.overloads = [result];
          return result;
        }
        function invoke(method, receiver) {
          var args = Array.prototype.slice.call(arguments, 2);
          return method.implementation ? method.implementation.apply(receiver, args) : method.call.apply(method, [receiver].concat(args));
        }
        var window = { mAttrs: { value: { flags: { value: 0x2000 } } }, devicePolicy: false, fail: false };
        var animator = { mWin: { value: window } };
        var secure = method(function () { return !!(this.mAttrs.value.flags.value & 0x2000) || this.devicePolicy; });
        // Model an ART-inlined call: surface creation reads flags without entering the hooked method.
        var create = method(function (argument) {
          if (this.mWin.value.fail) throw new Error('surface allocation failed');
          return { secure: !!(this.mWin.value.mAttrs.value.flags.value & 0x2000) || this.mWin.value.devicePolicy, argument: argument };
        });
        var update = method(function (enabled) { return enabled; });
        var Java = {
          perform: function (body) { body(); }, scheduleOnMainThread: function (body) { body(); },
          use: function (name) {
            used.push(name);
            if (name === 'android.os.Build$VERSION') return { SDK_INT: { value: \(api) } };
            if (name === 'com.android.server.wm.WindowState') return { isSecureLocked: secure };
            if (name === 'com.android.server.wm.WindowStateAnimator') return { createSurfaceLocked: create, setSecureLocked: update };
            throw new Error('Unexpected class ' + name);
          }
        };
        """)
        context.evaluateScript(ScreenCapturePolicy.agent)
        #expect(context.exception == nil)
        #expect(context.evaluateScript("messages.indexOf('MANDROIDE_CAPTURE_READY') >= 0")?.toBool() == true)
        return context
    }
}
