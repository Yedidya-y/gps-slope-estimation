import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import com.sun.net.httpserver.HttpsConfigurator;
import com.sun.net.httpserver.HttpsServer;
import java.io.IOException;
import java.io.InputStream;
import java.net.InetAddress;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.nio.file.StandardOpenOption;
import java.security.KeyStore;
import java.security.SecureRandom;
import java.time.LocalDateTime;
import java.time.format.DateTimeFormatter;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.Executors;
import java.util.regex.Pattern;
import javax.net.ssl.KeyManagerFactory;
import javax.net.ssl.SSLContext;

/**
 * Records GPS altitude sent by a web page that is open on a phone.
 *
 *   java PhoneRecorder.java <address for the phone> <output folder>
 *
 * The phone page is served over HTTPS, because browsers give location only to
 * secure pages. The page sends altitude and accuracy, never coordinates.
 * The monitor page is available only on this computer.
 */
public class PhoneRecorder {
    static final int PHONE_PORT = 8443;
    static final int MONITOR_PORT = 8080;
    static final int MAX_BODY_BYTES = 1_000_000;
    static final String NUMBER = "-?\\d{1,15}(?:\\.\\d{1,6})?";
    // sequence number, time [ms], altitude, altitude accuracy, horizontal accuracy (empty = unknown)
    static final Pattern SAMPLE = Pattern.compile(
            "(\\d{1,9}),(\\d{1,15}),(" + NUMBER + ")?,(" + NUMBER + ")?,(" + NUMBER + ")?");

    /** One press of "start" on the phone; one CSV file. */
    static class Recording {
        final String id;
        final Path file;
        final List<double[]> samples = new ArrayList<>();   // time [s], altitude [m] (NaN = unknown)
        int received;
        long firstTime_ms;
        long lastReceived_ms;

        Recording(String id, Path file) throws IOException {
            this.id = id;
            this.file = file;
            Files.writeString(file, "time_s,altitude_m,altitude_accuracy_m,horizontal_accuracy_m\n",
                    StandardOpenOption.CREATE_NEW);
        }
    }

    static Path outputFolder;
    static Path webFolder;
    static String phoneUrl;
    static Recording current;

    public static void main(String[] args) throws Exception {
        if (args.length != 2) {
            throw new IllegalArgumentException("Usage: java PhoneRecorder.java <address> <output folder>");
        }
        InetAddress address = InetAddress.getByName(args[0]);
        if (address.isAnyLocalAddress()) {
            throw new IllegalArgumentException("Give the address of the connection to the phone, not all addresses");
        }
        outputFolder = Files.createDirectories(Path.of(args[1]));
        webFolder = Path.of(System.getProperty("jdk.launcher.sourcefile", "PhoneRecorder.java"))
                .toAbsolutePath().getParent();

        // Only someone who sees this computer's screen knows the page address.
        String letters = "abcdefghjkmnpqrstuvwxyz23456789";
        SecureRandom random = new SecureRandom();
        StringBuilder code = new StringBuilder();
        for (int i = 0; i < 6; i++) code.append(letters.charAt(random.nextInt(letters.length())));
        phoneUrl = "https://" + args[0] + ":" + PHONE_PORT + "/" + code;

        HttpsServer phone = HttpsServer.create(new InetSocketAddress(address, PHONE_PORT), 0);
        phone.setHttpsConfigurator(new HttpsConfigurator(createTls(args[0])));
        phone.setExecutor(Executors.newFixedThreadPool(8));
        phone.createContext("/", exchange -> handle(exchange, () -> servePhone(exchange, "/" + code)));

        HttpServer monitor = HttpServer.create(
                new InetSocketAddress(InetAddress.getLoopbackAddress(), MONITOR_PORT), 0);
        monitor.setExecutor(Executors.newFixedThreadPool(4));
        monitor.createContext("/", exchange -> handle(exchange, () -> serveMonitor(exchange)));

        phone.start();
        monitor.start();
        System.out.println("Open on the phone:  " + phoneUrl);
        System.out.println("Monitor:            http://localhost:" + MONITOR_PORT);
    }

    interface Action { void run() throws IOException; }

    static void handle(HttpExchange exchange, Action action) {
        try (exchange) {
            action.run();
        } catch (Exception e) {
            e.printStackTrace();
        }
    }

    static void servePhone(HttpExchange exchange, String root) throws IOException {
        String path = exchange.getRequestURI().getPath();
        String method = exchange.getRequestMethod();
        if (path.equals(root) && method.equals("GET")) {
            reply(exchange, 200, "text/html", Files.readString(webFolder.resolve("phone.html")));
        } else if (path.startsWith(root + "/samples/") && method.equals("POST")) {
            receive(exchange, path.substring((root + "/samples/").length()));
        } else {
            reply(exchange, 404, "text/plain", "Not found");
        }
    }

    /** Stores new samples and answers with the number of samples received so far. */
    static void receive(HttpExchange exchange, String id) throws IOException {
        byte[] body;
        try (InputStream in = exchange.getRequestBody()) {
            body = in.readNBytes(MAX_BODY_BYTES + 1);
        }
        String[] lines = new String(body, StandardCharsets.US_ASCII).strip().split("\n");
        boolean valid = body.length <= MAX_BODY_BYTES && id.matches("[0-9a-f]{16}");
        for (String line : lines) valid = valid && SAMPLE.matcher(line).matches();
        if (!valid) {
            reply(exchange, 400, "text/plain", "Invalid data");
            return;
        }
        int received;
        synchronized (PhoneRecorder.class) {
            if (current == null || !current.id.equals(id)) {
                String time = LocalDateTime.now().format(DateTimeFormatter.ofPattern("yyyyMMdd_HHmmss_SSS"));
                current = new Recording(id, outputFolder.resolve("recording_" + time + ".csv"));
                System.out.println("New recording: " + current.file.getFileName());
            }
            StringBuilder rows = new StringBuilder();
            for (String line : lines) {
                String[] f = line.split(",", -1);
                if (Integer.parseInt(f[0]) != current.received) continue;    // resent after a lost answer
                long time_ms = Long.parseLong(f[1]);
                if (current.received == 0) current.firstTime_ms = time_ms;
                double time_s = (time_ms - current.firstTime_ms) / 1000.0;
                rows.append(String.format(Locale.ROOT, "%.3f,%s,%s,%s%n", time_s, f[2], f[3], f[4]));
                current.samples.add(new double[] {time_s, f[2].isEmpty() ? Double.NaN : Double.parseDouble(f[2])});
                current.received++;
            }
            Files.writeString(current.file, rows, StandardOpenOption.APPEND);
            current.lastReceived_ms = System.currentTimeMillis();
            received = current.received;
        }
        reply(exchange, 200, "text/plain", Integer.toString(received));
    }

    static void serveMonitor(HttpExchange exchange) throws IOException {
        String path = exchange.getRequestURI().getPath();
        if (path.equals("/")) {
            reply(exchange, 200, "text/html", Files.readString(webFolder.resolve("monitor.html")));
        } else if (path.equals("/status")) {
            reply(exchange, 200, "application/json", status());
        } else {
            reply(exchange, 404, "text/plain", "Not found");
        }
    }

    static synchronized String status() {
        StringBuilder json = new StringBuilder("{\"phoneUrl\":\"" + phoneUrl + "\"");
        if (current != null) {
            json.append(",\"file\":\"").append(current.file.getFileName()).append("\",\"silence_s\":")
                    .append((System.currentTimeMillis() - current.lastReceived_ms) / 1000).append(",\"samples\":[");
            for (int i = 0; i < current.samples.size(); i++) {
                double[] s = current.samples.get(i);
                json.append(i == 0 ? "[" : ",[").append(s[0]).append(',')
                        .append(Double.isNaN(s[1]) ? "null" : Double.toString(s[1])).append(']');
            }
            json.append(']');
        }
        return json.append('}').toString();
    }

    static void reply(HttpExchange exchange, int status, String type, String text) throws IOException {
        byte[] bytes = text.getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().set("Content-Type", type + "; charset=utf-8");
        exchange.getResponseHeaders().set("Cache-Control", "no-store");
        exchange.sendResponseHeaders(status, bytes.length);
        exchange.getResponseBody().write(bytes);
    }

    /** Makes a temporary self-signed certificate, so the phone shows a warning once. */
    static SSLContext createTls(String address) throws Exception {
        byte[] secret = new byte[24];
        new SecureRandom().nextBytes(secret);
        String password = java.util.HexFormat.of().formatHex(secret);
        Path folder = Files.createTempDirectory("phone-recorder");
        Path store = folder.resolve("key.p12");
        try {
            ProcessBuilder keytool = new ProcessBuilder(
                    Path.of(System.getProperty("java.home"), "bin", "keytool").toString(),
                    "-genkeypair", "-alias", "recorder", "-keyalg", "EC", "-groupname", "secp256r1",
                    "-dname", "CN=Phone Recorder", "-ext", "san=ip:" + address, "-validity", "7",
                    "-storetype", "PKCS12", "-keystore", store.toString(), "-storepass:env", "STORE_PASSWORD");
            keytool.environment().put("STORE_PASSWORD", password);
            int exit = keytool.redirectErrorStream(true).redirectOutput(ProcessBuilder.Redirect.DISCARD)
                    .start().waitFor();
            if (exit != 0) throw new IllegalStateException("keytool failed with code " + exit);

            KeyStore keys = KeyStore.getInstance("PKCS12");
            try (InputStream in = Files.newInputStream(store)) {
                keys.load(in, password.toCharArray());
            }
            KeyManagerFactory managers = KeyManagerFactory.getInstance(KeyManagerFactory.getDefaultAlgorithm());
            managers.init(keys, password.toCharArray());
            SSLContext tls = SSLContext.getInstance("TLS");
            tls.init(managers.getKeyManagers(), null, null);
            return tls;
        } finally {
            Files.deleteIfExists(store);
            Files.delete(folder);
        }
    }
}
