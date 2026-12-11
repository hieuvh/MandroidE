import java.net.DatagramPacket;
import java.net.DatagramSocket;
import java.net.InetAddress;
import java.net.SocketTimeoutException;
import java.nio.charset.StandardCharsets;

/** Test-only client for OpenArena's console on Android loopback. Never sends gameplay input. */
public final class RconClient {
    public static void main(String[] args) {
        try {
            java.io.PrintStream output = new java.io.PrintStream(new java.io.FileOutputStream(java.io.FileDescriptor.out));
            run(args, output); output.flush(); System.exit(0);
        } catch (Throwable error) {
            error.printStackTrace(new java.io.PrintStream(new java.io.FileOutputStream(java.io.FileDescriptor.err)));
            System.exit(1);
        }
    }
    private static void run(String[] args, java.io.PrintStream output) throws Exception {
        if (args.length != 2) throw new IllegalArgumentException("password command");
        byte[] body = ("rcon " + args[0] + " " + args[1]).getBytes(StandardCharsets.UTF_8);
        byte[] message = new byte[body.length + 4];
        java.util.Arrays.fill(message, 0, 4, (byte) 255);
        System.arraycopy(body, 0, message, 4, body.length);
        try (DatagramSocket socket = new DatagramSocket()) {
            socket.setSoTimeout(3000);
            socket.send(new DatagramPacket(message, message.length, InetAddress.getByName("127.0.0.1"), 27960));
            boolean received = false;
            while (true) {
                DatagramPacket reply = new DatagramPacket(new byte[16384], 16384);
                try { socket.receive(reply); }
                catch (SocketTimeoutException error) { if (received) break; throw error; }
                received = true; socket.setSoTimeout(150);
                String text = new String(reply.getData(), 4, reply.getLength() - 4, StandardCharsets.UTF_8);
                output.print(text.startsWith("print\n") ? text.substring(6) : text);
            }
        }
    }
}
