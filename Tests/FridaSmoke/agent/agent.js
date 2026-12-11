// Frida 17's raw create_script() no longer supplies a global Java bridge.
import Java from 'frida-java-bridge';

function installHooks() {
  send({kind: 'stage', stage: 'java-perform'});
  if (globalThis.PROBE_DEOPT_STRESS === true) {
    const workers = Java.use('app.mandroide.fridaprobe.Probe').startStress();
    if (workers !== 2) throw new Error('Java stress workers did not start');
    send({kind: 'deopt-stress', workers});
  }
  if (globalThis.PROBE_API32_COMPAT === true) {
    send({kind: 'api32-compat', ...globalThis.MandroidEApi32.install(Java)});
  }
  if (globalThis.PROBE_DEOPTIMIZE === true) Java.deoptimizeEverything();
  const Probe = Java.use('app.mandroide.fridaprobe.Probe');
  send({kind: 'stage', stage: 'class-loaded'});
  const marker = Probe.marker.overload('java.lang.String');
  const baseline = marker.call(Probe, 'control').toString();
  send({kind: 'stage', stage: 'baseline-called'});
  const token = globalThis.PROBE_TOKEN;
  if (typeof token !== 'string') throw new Error('Missing probe token');
  Probe.token.value = token;
  let observed = 0;
  marker.implementation = function (value) {
    const input = value.toString();
    const original = marker.call(this, value).toString();
    const replacement = 'hooked:' + input;
    if (input.startsWith(token + ':') && ++observed <= 3) {
      send({ kind: 'java-hook', token, input, original, replacement });
    }
    return replacement;
  };
  rpc.exports.cleanup = () => new Promise(resolve => {
    Java.perform(() => {
      marker.implementation = null;
      if (globalThis.PROBE_DEOPT_STRESS === true) Probe.stopStress();
      resolve(true);
    });
  });
  send({ kind: 'java-ready', available: Java.available, baseline, token });
}

Java.perform(() => {
  if (globalThis.PROBE_MAIN_THREAD === true) Java.scheduleOnMainThread(installHooks);
  else installHooks();
});
