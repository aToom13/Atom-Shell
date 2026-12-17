// Run: c++ -std=c++20 -fPIC tests/gpu-drm.cpp $(pkg-config --cflags --libs Qt6Core) -o /tmp/atom-shell-gpu-test && /tmp/atom-shell-gpu-test
#include "../plugin/src/Caelestia/Services/drmusage.hpp"

#include <qtemporarydir.h>
#include <cassert>
#include <cmath>
#include <iostream>

using namespace caelestia::services::drmusage;

int main() {
    QTemporaryDir proc;
    assert(proc.isValid());
    auto client = [&](const QString& pid, const QString& fd, const QByteArray& id, const QByteArray& busy,
                      const QByteArray& driver = "i915") {
        const QString base = proc.path() + '/' + pid;
        assert(QDir().mkpath(base + "/fd"));
        assert(QDir().mkpath(base + "/fdinfo"));
        assert(QFile::link("/dev/dri/renderD128", base + "/fd/" + fd));
        QFile info(base + "/fdinfo/" + fd);
        assert(info.open(QIODevice::WriteOnly));
        const QByteArray data = "drm-driver:\t" + driver + "\ndrm-pdev:\t0000:00:02.0\ndrm-client-id:\t" + id
            + "\ndrm-engine-render:\t" + busy + " ns\ndrm-engine-video:\t200 ns\ndrm-engine-capacity-video:\t2\n";
        assert(info.write(data) == data.size());
    };
    client("10", "3", "7", "100");
    client("10", "4", "7", "100"); // dup fd
    client("11", "3", "7", "100"); // inherited fd
    client("12", "3", "8", "50");
    client("13", "3", "9", "9000", "amdgpu"); // keep the sysfs path for AMD
    client("14", "3", "10", "invalid");
    client("not-a-pid", "3", "11", "9000");
    auto previous = read(proc.path());
    assert(previous.size() == 5); // two valid clients, malformed render counter skipped
    assert(previous.value("0000:00:02.0/7/render").busy == 100);
    assert(previous.value("0000:00:02.0/7/video").capacity == 2);
    assert(read(proc.path() + "/missing").isEmpty());

    Snapshot current = previous;
    current["0000:00:02.0/7/render"].busy += 30;
    current["0000:00:02.0/8/render"].busy += 20;
    current["0000:00:02.0/7/video"].busy += 80;
    assert(std::abs(percentage(previous, current, 100) - 0.5) < 0.0001);
    current["0000:00:02.0/7/video"].busy += 80;
    assert(std::abs(percentage(previous, current, 100) - 0.8) < 0.0001);
    current["0000:00:02.0/7/render"].busy += 1000;
    assert(percentage(previous, current, 100) == 1.0);
    assert(percentage(previous, current, 0) == 0.0);
    assert(percentage({}, current, 100) == 0.0); // new clients need a baseline
    assert(percentage(previous, {}, 100) == 0.0); // exited clients
    assert(percentage(current, previous, 100) == 0.0); // counter reset

    QElapsedTimer timer;
    timer.start();
    const auto live = read();
    std::cout << "PASS; live counters: " << live.size() << "; scan: " << timer.elapsed() << " ms\n";
}
