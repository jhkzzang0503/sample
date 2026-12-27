package demo.board;

import java.io.File;
import java.io.IOException;
import java.net.InetAddress;
import java.net.ServerSocket;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.Statement;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.stream.Stream;

/**
 * 시험용 PostgreSQL (#1299) — 설치하지 않고 풀어 둔 `tools/pgsql` 의 initdb · pg_ctl 을 불러 시험 한 번(JVM 하나)에 서버 하나를 띄운다.
 * 시험끼리는 데이터베이스로 나눈다({@link #newDatabase()}). 운영과 같은 DB 로 시험하려는 것이라 없으면 건너뛰지 않고 이유를 알리고 실패한다.
 *
 * <ul>
 *   <li>실행 파일: 환경 변수 BOARD_PG_HOME → 레포 최상위 tools/pgsql → (이슈 작업 폴더면) 원래 레포 폴더의 tools/pgsql</li>
 *   <li>포트는 빈 것을 받고 자료 폴더는 돌릴 때마다 임시 폴더 아래 새로 만든다 — 작업 폴더 여럿이 동시에 돌려도 겹치지 않는다</li>
 *   <li>끝나면(JVM 종료 훅) 서버를 끄고 자료 폴더를 지운다. 강제로 죽어 남은 것은 다음 실행이 시작할 때 치운다(주인 프로세스가 없는 것만)</li>
 *   <li>127.0.0.1 에서만 받는다. pg_ctl 은 출력을 파일로 돌려 부른다(안 그러면 Windows 에서 돌아오지 않는다)</li>
 * </ul>
 */
public final class PgTestServer {

    /** 시험 DB 의 주인 계정 — 비밀번호 없이 127.0.0.1 에서만 받는다(initdb -A trust). */
    public static final String USER = "board";

    private static final String DIR_PREFIX = "board-pgtest-";
    private static final String OWNER_FILE = "owner.pid";
    private static final boolean WINDOWS = System.getProperty("os.name", "").toLowerCase().contains("win");
    private static final File NULL_FILE = new File(WINDOWS ? "NUL" : "/dev/null");

    private static PgTestServer instance;

    private final Path bin;
    private final Path work;
    private final int port;
    private final AtomicInteger seq = new AtomicInteger();

    private PgTestServer(Path bin, Path work, int port) {
        this.bin = bin;
        this.work = work;
        this.port = port;
    }

    /** 서버를 돌려준다 — 처음 부를 때 한 번 띄운다. */
    public static synchronized PgTestServer get() {
        if (instance == null) {
            try {
                instance = start();
            } catch (IOException | InterruptedException e) {
                throw new IllegalStateException("시험용 PostgreSQL 을 띄우지 못했습니다: " + e.getMessage(), e);
            }
        }
        return instance;
    }

    /** 빈 데이터베이스를 새로 만들고 그 접속 주소를 돌려준다. */
    public String newDatabase() {
        String name = "t" + seq.incrementAndGet();
        try (Connection c = DriverManager.getConnection(url("postgres"), USER, "");
                Statement s = c.createStatement()) {
            s.execute("CREATE DATABASE " + name
                    + " TEMPLATE template0 ENCODING 'UTF8' LOCALE_PROVIDER builtin BUILTIN_LOCALE 'C.UTF-8'");
        } catch (Exception e) {
            throw new IllegalStateException("시험 데이터베이스를 만들지 못했습니다: " + e.getMessage(), e);
        }
        return url(name);
    }

    public String url(String database) {
        return "jdbc:postgresql://127.0.0.1:" + port + "/" + database;
    }

    private static PgTestServer start() throws IOException, InterruptedException {
        Path bin = findHome().resolve("bin");
        Path tmp = Path.of(System.getProperty("java.io.tmpdir"));
        sweepLeftovers(bin, tmp);

        Path work = Files.createTempDirectory(tmp, DIR_PREFIX);
        try {
            Files.writeString(work.resolve(OWNER_FILE), Long.toString(ProcessHandle.current().pid()));
            Path data = work.resolve("data");
            run(work.resolve("initdb.out"), exe(bin, "initdb"), "-D", data.toString(), "-U", USER, "-A", "trust",
                    "-E", "UTF8", "--locale-provider=builtin", "--builtin-locale=C.UTF-8", "--locale=C");

            // 빈 포트를 받아 띄운다 — 받은 뒤 띄우기 전에 남이 가져갈 수 있어 몇 번 다시 한다
            IOException last = null;
            for (int i = 0; i < 3; i++) {
                int port = freePort();
                // 스프링 문맥마다 접속 풀이 따로라 접속 한도를 넉넉히 둔다. fsync 는 버릴 자료라 끈다(동작은 같고 빠르다).
                String opts = "-p " + port + " -c listen_addresses=127.0.0.1 -c max_connections=300 -c fsync=off";
                try {
                    run(work.resolve("pg_ctl.out"), exe(bin, "pg_ctl"), "-D", data.toString(), "-l", work.resolve("pg.log").toString(),
                            "-o", opts, "-w", "start");
                } catch (IOException e) {
                    // 원인(서버 로그 끝)은 폴더를 지우기 전에 문구에 싣는다. 반쯤 뜬 서버가 있으면 다시 하기 전에 끈다
                    last = new IOException(e.getMessage() + tail("서버 로그", work.resolve("pg.log")), e);
                    stop(bin, work);
                    continue;
                }
                PgTestServer server = new PgTestServer(bin, work, port);
                Runtime.getRuntime().addShutdownHook(new Thread(server::stopAndDelete, "pg-test-stop"));
                return server;
            }
            throw last;
        } catch (IOException | InterruptedException | RuntimeException e) {
            // 못 띄운 길에서도 먼저 끄고 지운다 — 서버를 남긴 채 자료 폴더만 지우지 않는다
            stop(bin, work);
            deleteTree(work);
            throw e;
        }
    }

    private void stopAndDelete() {
        stop(bin, work);
        deleteTree(work);
    }

    /** 실행 파일 폴더를 찾는다. 없거나 쓸 수 없으면 이유를 알리고 실패한다. */
    private static Path findHome() throws IOException {
        List<Path> tried = new ArrayList<>();
        String env = System.getenv("BOARD_PG_HOME");
        if (env != null && !env.isBlank()) {
            tried.add(Path.of(env));
        } else {
            Path root = repoRoot();
            if (root != null) {
                tried.add(root.resolve("tools").resolve("pgsql"));
                Path main = mainRepoOf(root);
                if (main != null && !main.equals(root)) tried.add(main.resolve("tools").resolve("pgsql"));
            }
        }
        for (Path home : tried) {
            if (Files.isRegularFile(exe(home.resolve("bin"), "initdb")) && Files.isRegularFile(exe(home.resolve("bin"), "pg_ctl"))) {
                Path real = home.toAbsolutePath().normalize();
                if (!real.toString().chars().allMatch(ch -> ch < 128)) {
                    throw new IllegalStateException("PostgreSQL 실행 파일 경로에 영문 · 숫자가 아닌 글자가 있어 띄울 수 없습니다: " + real
                            + " — 영문 경로로 옮기거나 환경 변수 BOARD_PG_HOME 으로 영문 경로의 폴더를 가리키세요 (README 「PostgreSQL 준비」)");
                }
                return real;
            }
        }
        throw new IllegalStateException("시험에 쓸 PostgreSQL 실행 파일(bin/initdb · bin/pg_ctl)이 없습니다. 찾아본 곳: " + tried
                + " — 레포 최상위 tools/pgsql 에 풀어 두거나 환경 변수 BOARD_PG_HOME 으로 가리키세요 (README 「PostgreSQL 준비」)");
    }

    /** 지금 폴더에서 위로 올라가며 .git 이 있는 폴더(레포 최상위)를 찾는다. */
    private static Path repoRoot() {
        for (Path p = Path.of("").toAbsolutePath(); p != null; p = p.getParent()) {
            if (Files.exists(p.resolve(".git"))) return p;
        }
        return null;
    }

    /** 이슈 작업 폴더(git worktree)면 원래 레포 폴더를 돌려준다 — .git 파일의 gitdir → 그 안의 commondir 를 따라간다. 아니면 null. */
    private static Path mainRepoOf(Path root) throws IOException {
        Path dotGit = root.resolve(".git");
        if (!Files.isRegularFile(dotGit)) return null;
        String line = Files.readString(dotGit, StandardCharsets.UTF_8).strip();
        if (!line.startsWith("gitdir:")) return null;
        Path gitDir = root.resolve(line.substring("gitdir:".length()).strip()).normalize();
        Path commonFile = gitDir.resolve("commondir");
        if (!Files.isRegularFile(commonFile)) return null;
        Path common = gitDir.resolve(Files.readString(commonFile, StandardCharsets.UTF_8).strip()).normalize();
        return common.getParent();
    }

    /** 앞선 실행이 강제로 죽어 남긴 서버 · 자료 폴더를 치운다 — 주인 프로세스가 살아 있는 것(동시에 도는 다른 시험)은 건드리지 않는다. */
    private static void sweepLeftovers(Path bin, Path tmp) {
        try (Stream<Path> dirs = Files.list(tmp)) {
            for (Path dir : dirs.filter(d -> d.getFileName().toString().startsWith(DIR_PREFIX)).toList()) {
                Path owner = dir.resolve(OWNER_FILE);
                if (!Files.isRegularFile(owner)) continue; // 막 만들어지는 중일 수 있다
                long pid;
                try {
                    pid = Long.parseLong(Files.readString(owner).strip());
                } catch (IOException | NumberFormatException e) {
                    continue;
                }
                if (ProcessHandle.of(pid).map(ProcessHandle::isAlive).orElse(false)) continue;
                stop(bin, dir);
                deleteTree(dir);
            }
        } catch (IOException e) {
            // 치우지 못해도 시험은 한다
        }
    }

    private static void stop(Path bin, Path work) {
        Path data = work.resolve("data");
        if (!Files.exists(data.resolve("postmaster.pid"))) return;
        try {
            run(work.resolve("pg_ctl.out"), exe(bin, "pg_ctl"), "-D", data.toString(), "-m", "immediate", "-w", "stop");
        } catch (IOException | InterruptedException e) {
            // 이미 꺼졌거나 끄지 못했다 — 남으면 다음 실행이 치운다
        }
    }

    private static void deleteTree(Path dir) {
        for (int i = 0; i < 5 && Files.exists(dir); i++) { // Windows 는 막 끈 서버의 파일을 잠깐 쥐고 있다
            try (Stream<Path> walk = Files.walk(dir)) {
                walk.sorted(Comparator.reverseOrder()).forEach(p -> p.toFile().delete());
            } catch (IOException | RuntimeException e) {
                // 다시 해 본다
            }
            if (Files.exists(dir)) {
                try {
                    Thread.sleep(300);
                } catch (InterruptedException e) {
                    Thread.currentThread().interrupt();
                    return;
                }
            }
        }
    }

    private static Path exe(Path bin, String name) {
        return bin.resolve(WINDOWS ? name + ".exe" : name);
    }

    private static int freePort() throws IOException {
        try (ServerSocket s = new ServerSocket(0, 1, InetAddress.getLoopbackAddress())) {
            return s.getLocalPort();
        }
    }

    /** 명령을 부르고 끝나기를 기다린다 — 출력은 파일로, 입력은 비운다. 0 이 아니면 그 출력 끝을 붙여 실패한다. */
    private static void run(Path out, Path exe, String... args) throws IOException, InterruptedException {
        List<String> cmd = new ArrayList<>();
        cmd.add(exe.toString());
        cmd.addAll(List.of(args));
        ProcessBuilder pb = new ProcessBuilder(cmd);
        pb.environment().put("LC_MESSAGES", "C"); // 메시지를 영문으로 — PC 언어(예: CP949)로 나오면 실패 문구에서 글자가 깨진다
        Process p = pb
                .redirectErrorStream(true)
                .redirectOutput(ProcessBuilder.Redirect.appendTo(out.toFile()))
                .redirectInput(ProcessBuilder.Redirect.from(NULL_FILE))
                .start();
        if (!p.waitFor(120, TimeUnit.SECONDS)) {
            p.destroyForcibly();
            throw new IOException(exe.getFileName() + " 이 120초 안에 끝나지 않았습니다");
        }
        if (p.exitValue() != 0) {
            throw new IOException(exe.getFileName() + " 종료 코드 " + p.exitValue() + tail("출력", out));
        }
    }

    /** 파일 끝 몇 줄 — 실패 문구에 싣는다(임시 폴더는 곧 지워지므로 경로만 적으면 원인을 볼 수 없다). */
    private static String tail(String label, Path file) {
        try {
            // PC 언어로 적힌 줄이 섞일 수 있다 — 글자가 깨져도 읽기는 실패하지 않게 바이트로 읽어 푼다
            List<String> lines = new String(Files.readAllBytes(file), StandardCharsets.UTF_8).lines().toList();
            int from = Math.max(0, lines.size() - 15);
            return lines.isEmpty() ? "" : "\n--- " + label + " 끝 ---\n" + String.join("\n", lines.subList(from, lines.size()));
        } catch (IOException | RuntimeException e) {
            return "";
        }
    }
}
