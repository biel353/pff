#!/usr/bin/env bash
set -euo pipefail
mkdir -p .github/workflows app/src/main/res/layout app/src/main/java/com/android/audiofx daemon

cat > app/src/main/AndroidManifest.xml <<'FILE_A'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.android.audiofx">
    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="35"/>
    <uses-permission android:name="moe.shizuku.manager.permission.API_V23"/>
    <application android:label="Audio FX"
        android:theme="@android:style/Theme.Material.NoActionBar"
        android:allowBackup="false">
        <provider
            android:name="rikka.shizuku.ShizukuProvider"
            android:authorities="com.android.audiofx.shizuku"
            android:multiprocess="false" android:enabled="true" android:exported="true"
            android:permission="android.permission.INTERACT_ACROSS_USERS_FULL"/>
        <activity android:name=".MainActivity" android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN"/>
                <category android:name="android.intent.category.LAUNCHER"/>
            </intent-filter>
        </activity>
    </application>
</manifest>
FILE_A

cat > app/src/main/res/layout/activity_main.xml <<'FILE_B'
<?xml version="1.0" encoding="utf-8"?>
<LinearLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent" android:layout_height="match_parent"
    android:orientation="vertical" android:padding="20dp"
    android:background="#0B0F14">

    <TextView android:layout_width="wrap_content" android:layout_height="wrap_content"
        android:text="PRECISION" android:textColor="#16E0A3"
        android:textSize="26sp" android:textStyle="bold" android:letterSpacing="0.25"/>

    <TextView android:id="@+id/status" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:layout_marginTop="6dp"
        android:text="aguardando" android:textColor="#7C8B9A" android:textSize="13sp"/>

    <Switch android:id="@+id/swFull" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:layout_marginTop="28dp"
        android:text="Precision Full" android:textColor="#E8EEF4"
        android:textSize="17sp" android:showText="false"/>

    <TextView android:layout_width="match_parent" android:layout_height="wrap_content"
        android:text="snap 100% na cabeca, sem pinar" android:textColor="#5C6B7A"
        android:textSize="12sp"/>

    <Switch android:id="@+id/swBasic" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:layout_marginTop="22dp"
        android:text="Precision Basic" android:textColor="#E8EEF4"
        android:textSize="17sp" android:showText="false"/>

    <TextView android:layout_width="match_parent" android:layout_height="wrap_content"
        android:text="mesma logica, forca 32% e FOV menor" android:textColor="#5C6B7A"
        android:textSize="12sp"/>

    <Button android:id="@+id/btnStart" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:layout_marginTop="34dp"
        android:text="INJETAR" android:backgroundTint="#16E0A3"
        android:textColor="#04110C"/>

    <Button android:id="@+id/btnStop" android:layout_width="match_parent"
        android:layout_height="wrap_content" android:layout_marginTop="10dp"
        android:text="PARAR / DESANEXAR" android:backgroundTint="#1A232C"
        android:textColor="#E8EEF4"/>

    <TextView android:id="@+id/log" android:layout_width="match_parent"
        android:layout_height="0dp" android:layout_weight="1"
        android:layout_marginTop="18dp" android:textColor="#8FA0B0"
        android:textSize="11sp" android:fontFamily="monospace"/>
</LinearLayout>
FILE_B

cat > app/src/main/java/com/android/audiofx/MainActivity.java <<'FILE_C'
package com.android.audiofx;

import android.app.Activity;
import android.content.pm.PackageManager;
import android.os.Bundle;
import android.widget.*;
import java.io.*;
import rikka.shizuku.Shizuku;

public class MainActivity extends Activity {

    private static final int REQ = 7;
    private final File DIR  = new File("/data/local/tmp/.af");
    private final File MODE = new File(DIR, "m");
    private final File LOG  = new File(DIR, "l");
    private Switch swFull, swBasic;
    private boolean on = false, pendente = false, root = false;

    private void sleep(int ms) { try { Thread.sleep(ms); } catch (Exception ignored) {} }
    private void toast(String s) { runOnUiThread(() -> Toast.makeText(this, s, Toast.LENGTH_SHORT).show()); }

    private String su(String c) {
        try {
            Process p = new ProcessBuilder("su", "-c", c).redirectErrorStream(true).start();
            String o = new BufferedReader(new InputStreamReader(p.getInputStream())).readLine();
            p.waitFor();
            return o == null ? "" : o.trim();
        } catch (Exception e) { return ""; }
    }

    private String shz(String c) {
        try {
            java.lang.reflect.Method m = Shizuku.class.getDeclaredMethod("newProcess", String[].class, String[].class, String.class); m.setAccessible(true); Process p = (Process) m.invoke(null, new Object[]{new String[]{"sh", "-c", c}, null, null});
            String o = new BufferedReader(new InputStreamReader(p.getInputStream())).readLine();
            p.waitFor();
            return o == null ? "" : o.trim();
        } catch (Exception e) { return ""; }
    }

    private String run(String c) { return root ? su(c) : shz(c); }

    private void modo(int m) {
        for (int i = 0; i < 12; i++) {
            try (FileOutputStream f = new FileOutputStream(MODE)) {
                f.write(String.valueOf(m).getBytes());
                return;
            } catch (Exception e) { sleep(150); }
        }
        toast("nao consegui escrever o modo");
    }

    @Override protected void onCreate(Bundle b) {
        super.onCreate(b);
        setContentView(R.layout.activity_main);

        TextView st = findViewById(R.id.status), lg = findViewById(R.id.log);
        swFull = findViewById(R.id.swFull);
        swBasic = findViewById(R.id.swBasic);

        Shizuku.addRequestPermissionResultListener((code, res) -> {
            if (code == REQ && res == PackageManager.PERMISSION_GRANTED && pendente) {
                pendente = false; iniciar();
            }
        });

        swFull.setOnCheckedChangeListener((v, c) -> { if (c) { swBasic.setChecked(false); if (on) modo(2); } else if (!swBasic.isChecked() && on) modo(0); });
        swBasic.setOnCheckedChangeListener((v, c) -> { if (c) { swFull.setChecked(false); if (on) modo(1); } else if (!swFull.isChecked() && on) modo(0); });

        findViewById(R.id.btnStart).setOnClickListener(v -> {
            root = "0".equals(su("id -u"));
            if (root) { iniciar(); return; }
            if (!Shizuku.pingBinder()) { st.setText("Shizuku parado (abra o Shizuku)"); return; }
            if (Shizuku.checkSelfPermission() == PackageManager.PERMISSION_GRANTED) { iniciar(); return; }
            pendente = true; Shizuku.requestPermission(REQ);
        });

        findViewById(R.id.btnStop).setOnClickListener(v -> {
            modo(0);
            run("pkill -f libaudiofl");
            on = false; st.setText("desanexado");
        });

        new Thread(() -> {
            while (true) {
                final String t = LOG.exists() ? tail(LOG) : "";
                runOnUiThread(() -> lg.setText(t));
                sleep(800);
            }
        }).start();
    }

    private void iniciar() {
        TextView st = findViewById(R.id.status);

        String pid = run("pidof com.dts.freefireth || pidof com.dts.freefiremax");
        if (pid.isEmpty()) { st.setText("abra o Free Fire primeiro"); return; }

        boolean is64 = run("grep -q lib64 /proc/" + pid + "/maps && echo 64 || echo 32").contains("64");

        File bin = new File(DIR, "libaudiofl");
        try {
            DIR.mkdirs();
            String name = is64 ? "libaudiofl64" : "libaudiofl32";
            try (InputStream i = getAssets().open(name); OutputStream o = new FileOutputStream(bin)) { i.transferTo(o); }
        } catch (Exception e) { st.setText("extract: " + e.getMessage()); return; }

        run("chmod 755 " + bin + "; pkill -f libaudiofl; nohup " + bin + " >/dev/null 2>&1 &");
        sleep(700);

        on = true;
        st.setText((root ? "root" : "shizuku") + " " + (is64 ? "64" : "32") + " bits");
        modo(swFull.isChecked() ? 2 : swBasic.isChecked() ? 1 : 0);
    }

    private String tail(File f) {
        try (RandomAccessFile r = new RandomAccessFile(f, "r")) {
            long n = Math.min(r.length(), 1400);
            byte[] buf = new byte[(int) n];
            r.seek(r.length() - n); r.readFully(buf);
            return new String(buf);
        } catch (Exception e) { return ""; }
    }
}
FILE_C

cat > daemon/CMakeLists.txt <<'FILE_D'
cmake_minimum_required(VERSION 3.22)
project(precisionff CXX)
set(CMAKE_CXX_STANDARD 17)
add_executable(precisionff daemon.cpp)
target_link_libraries(precisionff log)
set_target_properties(precisionff PROPERTIES SUFFIX "")
FILE_D

cat > daemon/daemon.cpp <<'FILE_E'
#include <cstdio>
#include <cstdarg>
#include <cstring>
#include <cstdlib>
#include <ctime>
#include <cmath>
#include <unistd.h>
#include <fcntl.h>
#include <dirent.h>
#include <signal.h>
#include <sys/stat.h>
#include <sys/prctl.h>
#include <sys/ptrace.h>
#include <sys/wait.h>
#include <sys/uio.h>

static const char* DIR  = "/data/local/tmp/.af";
static const char* MODE = "/data/local/tmp/.af/m";
static const char* LOG  = "/data/local/tmp/.af/l";

struct Off {
    uintptr_t localPlayer = 0x000000;
    uintptr_t playerArray = 0x000000;
    uintptr_t playerCount = 0x000000;
    uintptr_t aimYaw      = 0x000000;
    uintptr_t aimPitch    = 0x000000;
    uintptr_t headPos     = 0x000000;
    uintptr_t team        = 0x000000;
    uintptr_t health      = 0x000000;
    uintptr_t stride      = 0x8;
} OFF;

struct Vec3 { float x, y, z; };
struct Cfg { float strength; float fov; int cd; };
static const Cfg CFG_BASIC = { 0.32f, 2.2f, 8  };
static const Cfg CFG_FULL  = { 1.00f, 4.5f, 12 };

static pid_t g_pid = -1;
static uintptr_t g_base = 0;
static unsigned int g_seed = 0;

static void logf(const char* f, ...) {
    char b[256]; va_list ap; va_start(ap, f); vsnprintf(b, sizeof b, f, ap); va_end(ap);
    int fd = open(LOG, O_WRONLY | O_CREAT | O_APPEND, 0666);
    if (fd >= 0) { dprintf(fd, "%s\n", b); close(fd); }
}
static int rnd(int n) { g_seed = g_seed * 1103515245u + 12345u; return (g_seed >> 16) % n; }

static void preparar() {
    mkdir(DIR, 0755);
    int fd = open(MODE, O_WRONLY | O_CREAT, 0666); if (fd >= 0) close(fd);
    fd = open(LOG, O_WRONLY | O_CREAT | O_TRUNC, 0666); if (fd >= 0) close(fd);
    chmod(MODE, 0666); chmod(LOG, 0666);
}

static int getMode() {
    int fd = open(MODE, O_RDONLY); if (fd < 0) return 0;
    char b[8] = {0}; read(fd, b, 7); close(fd); return atoi(b);
}

static pid_t findPid() {
    const char* a[] = { "com.dts.freefireth", "com.dts.freefiremax" };
    DIR* d = opendir("/proc"); if (!d) return -1;
    struct dirent* e;
    while ((e = readdir(d))) {
        if (e->d_name[0] < '0' || e->d_name[0] > '9') continue;
        char p[64]; snprintf(p, sizeof p, "/proc/%s/cmdline", e->d_name);
        int fd = open(p, O_RDONLY); if (fd < 0) continue;
        char b[256] = {0}; read(fd, b, 255); close(fd);
        for (auto x : a) if (!strcmp(b, x)) { pid_t r = atoi(e->d_name); closedir(d); return r; }
    }
    closedir(d); return -1;
}

static uintptr_t findMod(const char* n) {
    char p[64]; snprintf(p, sizeof p, "/proc/%d/maps", g_pid);
    FILE* f = fopen(p, "r"); if (!f) return 0;
    char l[512]; uintptr_t b = 0;
    while (fgets(l, sizeof l, f)) {
        if (!strstr(l, n)) continue;
        uintptr_t s = strtoull(l, nullptr, 16);
        if (!b || s < b) b = s;
    }
    fclose(f); return b;
}

static bool rd(uintptr_t a, void* o, size_t n) {
    struct iovec l{o, n}, r{(void*)a, n};
    return process_vm_readv(g_pid, &l, 1, &r, 1, 0) == (ssize_t)n;
}
static bool wr(uintptr_t a, const void* i, size_t n) {
    struct iovec l{(void*)i, n}, r{(void*)a, n};
    return process_vm_writev(g_pid, &l, 1, &r, 1, 0) == (ssize_t)n;
}
template <class T> static T rdv(uintptr_t a) { T v{}; rd(a, &v, sizeof(T)); return v; }

static float n180(float a) { while (a > 180) a -= 360; while (a < -180) a += 360; return a; }
static float aYaw(const Vec3& c, const Vec3& t) { return atan2f(t.x - c.x, t.z - c.z) * 57.29578f; }
static float aPit(const Vec3& c, const Vec3& t) {
    float dx = t.x - c.x, dy = t.y - c.y, dz = t.z - c.z;
    return -atan2f(dy, sqrtf(dx*dx + dz*dz)) * 57.29578f;
}

static bool emJogo() {
    FILE* p = popen("dumpsys window 2>/dev/null | grep -m1 mCurrentFocus", "r");
    if (!p) return true;
    char b[512] = {0}; fgets(b, sizeof b, p); pclose(p);
    return strstr(b, "freefire");
}

static bool alvo(uintptr_t lp, const Vec3& cam, float y, float p, float fov, Vec3& out) {
    uintptr_t arr = rdv<uintptr_t>(g_base + OFF.playerArray);
    int32_t n = rdv<int32_t>(g_base + OFF.playerCount);
    if (!arr || n <= 0 || n > 64) return false;
    int meu = rdv<int32_t>(lp + OFF.team);
    float best = fov; bool ok = false;
    for (int i = 0; i < n; i++) {
        uintptr_t e = rdv<uintptr_t>(arr + i * OFF.stride);
        if (!e || e == lp) continue;
        if (rdv<int32_t>(e + OFF.team) == meu) continue;
        if (rdv<float>(e + OFF.health) <= 0) continue;
        Vec3 h = rdv<Vec3>(e + OFF.headPos);
        float d = sqrtf(powf(n180(aYaw(cam, h) - y), 2) + powf(n180(aPit(cam, h) - p), 2));
        if (d < best) { best = d; out = h; ok = true; }
    }
    return ok;
}

int main() {
    g_seed = (unsigned)time(nullptr) ^ getpid();
    prctl(PR_SET_NAME, "audiofl", 0, 0, 0);
    preparar();

    g_pid = findPid();
    if (g_pid <= 0) { logf("jogo nao encontrado"); return 1; }
    g_base = findMod("libil2cpp.so");
    if (!g_base) { logf("libil2cpp ausente"); return 1; }
    if (ptrace(PTRACE_ATTACH, g_pid, nullptr, nullptr) < 0) { logf("ptrace negado"); return 1; }
    int st; waitpid(g_pid, &st, 0);
    ptrace(PTRACE_CONT, g_pid, nullptr, nullptr);
    logf("anexado %d", g_pid);

    int cd = 0, last = -1, tick = 0;
    bool foco = true;

    while (true) {
        if (kill(g_pid, 0) != 0) { logf("processo morreu"); break; }
        if (++tick % 220 == 0) foco = emJogo();

        int m = getMode();
        if (m != last) { cd = 0; last = m; }
        if (m <= 0 || !foco) { usleep(20000); continue; }

        uintptr_t lp = rdv<uintptr_t>(g_base + OFF.localPlayer);
        if (!lp) { usleep(8000); continue; }

        float y = rdv<float>(lp + OFF.aimYaw), p = rdv<float>(lp + OFF.aimPitch);
        Vec3 cam = rdv<Vec3>(lp + OFF.headPos);
        const Cfg& c = (m == 2) ? CFG_FULL : CFG_BASIC;

        if (cd > 0) { cd--; usleep(8000); continue; }

        Vec3 t;
        if (alvo(lp, cam, y, p, c.fov, t)) {
            float dy = n180(aYaw(cam, t) - y) * c.strength + (rnd(21) - 10) * 0.012f;
            float dp = n180(aPit(cam, t) - p) * c.strength + (rnd(21) - 10) * 0.012f;
            wr(lp + OFF.aimYaw,   &(float&)(y += dy), 4);
            wr(lp + OFF.aimPitch, &(float&)(p += dp), 4);
            cd = c.cd + rnd(6);
        }
        usleep(8000);
    }

    ptrace(PTRACE_DETACH, g_pid, nullptr, nullptr);
    logf("saiu");
    unlink(MODE);
    rmdir(DIR);
    return 0;
}
FILE_E

SDK="${ANDROID_HOME:-$HOME/Android/Sdk}"
BT="$(ls -d "$SDK"/build-tools/* 2>/dev/null | sort -V | tail -1)"
PLAT="$(ls -d "$SDK"/platforms/android-* 2>/dev/null | sort -V | tail -1)"
NDK="$(ls -d "$SDK"/ndk/* 2>/dev/null | sort -V | tail -1)"
[ -n "${BT:-}" ] && [ -n "${PLAT:-}" ] && [ -n "${NDK:-}" ] || {
  echo "sdkmanager \"build-tools;35.0.0\" \"platforms;android-35\" \"ndk;27.0.12077973\""; exit 1; }

TC="$NDK/build/cmake/android.toolchain.cmake"; JAR="$PLAT/android.jar"
OUT=build; rm -rf "$OUT" libs app/src/main/assets
mkdir -p "$OUT/gen" "$OUT/classes" "$OUT/dex" libs app/src/main/assets

M=https://repo1.maven.org/maven2
curl -fsSL -o "$OUT/api.aar"  "$M/dev/rikka/shizuku/api/13.1.5/api-13.1.5.aar"
curl -fsSL -o "$OUT/prov.aar" "$M/dev/rikka/shizuku/provider/13.1.5/provider-13.1.5.aar"
curl -fsSL -o libs/annot.jar  "$M/androidx/annotation/annotation/1.7.1/annotation-1.7.1.jar" || true
unzip -o -j "$OUT/api.aar"  classes.jar -d libs >/dev/null
unzip -o -j "$OUT/prov.aar" classes.jar -d libs >/dev/null

for abi in arm64-v8a armeabi-v7a; do
  cmake -S daemon -B "$OUT/d-$abi" -DCMAKE_TOOLCHAIN_FILE="$TC" \
    -DANDROID_ABI=$abi -DANDROID_PLATFORM=android-26 -DCMAKE_BUILD_TYPE=Release >/dev/null
  cmake --build "$OUT/d-$abi" -j >/dev/null
done
cp "$OUT/d-arm64-v8a/precisionff"   app/src/main/assets/libaudiofl64
cp "$OUT/d-armeabi-v7a/precisionff" app/src/main/assets/libaudiofl32

"$BT/aapt2" compile --dir app/src/main/res -o "$OUT/res.zip"
"$BT/aapt2" link -o "$OUT/base.apk" -I "$JAR" \
  --manifest app/src/main/AndroidManifest.xml -A app/src/main/assets \
  --java "$OUT/gen" "$OUT/res.zip"

CP="$JAR:$(ls libs/*.jar | tr '\n' ':')"
javac -nowarn -source 17 -target 17 -bootclasspath "$JAR" -classpath "$CP" \
  -d "$OUT/classes" $(find app/src/main/java "$OUT/gen" -name '*.java')

"$BT/d8" --lib "$JAR" --min-api 26 --output "$OUT/dex" \
  $(find "$OUT/classes" -name '*.class') $(ls libs/*.jar)

cp "$OUT/base.apk" "$OUT/u.apk"; (cd "$OUT/dex" && zip -q "../u.apk" classes.dex)
"$BT/zipalign" -f -p 4 "$OUT/u.apk" "$OUT/a.apk"

KS="$HOME/.pff.keystore"
[ -f "$KS" ] || keytool -genkeypair -keystore "$KS" -alias pff -keyalg RSA -keysize 2048 \
  -validity 10000 -storepass pff123 -keypass pff123 -dname "CN=PFF" >/dev/null 2>&1

"$BT/apksigner" sign --ks "$KS" --ks-pass pass:pff123 --key-pass pass:pff123 \
  --out PrecisionFF.apk "$OUT/a.apk"
echo "APK: $(pwd)/PrecisionFF.apk"
