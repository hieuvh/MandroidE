package app.mandroide.fridaprobe;

public final class Probe {
    public static volatile String token = "baseline";
    public static volatile String lastResult = "";
    private static volatile boolean stressing;
    private static volatile long checksum;
    private static final java.util.concurrent.atomic.AtomicInteger started =
        new java.util.concurrent.atomic.AtomicInteger();
    private static Thread[] workers;

    // Native Java workers change stack depth while the agent deoptimizes ART.
    // They never call JavaScript and are enabled only by the stress test flag.
    public static synchronized int startStress() {
        stopStress();
        started.set(0);
        stressing = true;
        workers = new Thread[2];
        for (int i = 0; i < workers.length; i++) {
            workers[i] = new Thread(new Runnable() {
                @Override public void run() {
                    started.incrementAndGet();
                    long n = 1;
                    while (stressing) {
                        checksum = frames((int) (n & 31) + 1, n);
                        n++;
                        Thread.yield();
                    }
                }
            }, "Probe-deopt-" + i);
            workers[i].start();
        }
        long deadline = System.nanoTime() + 2000000000L;
        while (started.get() != workers.length && System.nanoTime() < deadline) Thread.yield();
        return started.get();
    }

    private static long frames(int depth, long n) {
        if (depth == 0) return n ^ checksum;
        return frames(depth - 1, n * 31 + depth) + depth;
    }

    public static synchronized void stopStress() {
        stressing = false;
        if (workers == null) return;
        for (Thread worker : workers) {
            try { worker.join(1000); }
            catch (InterruptedException e) { Thread.currentThread().interrupt(); }
        }
        workers = null;
    }

    public static String marker(String value) {
        return "original:" + value;
    }
}
