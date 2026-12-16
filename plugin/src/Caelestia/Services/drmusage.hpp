#pragma once

#include <qdir.h>
#include <qelapsedtimer.h>
#include <qfile.h>
#include <qfileinfo.h>
#include <qhash.h>
#include <qset.h>

#include <algorithm>
#include <utility>

namespace caelestia::services::drmusage {

struct Counter {
    QByteArray engine;
    quint64 busy;
    quint64 capacity;
};
using Snapshot = QHash<QByteArray, Counter>;

inline Snapshot read(const QString& procRoot = QStringLiteral("/proc")) {
    Snapshot result;
    QSet<QByteArray> seen;
    for (const QString& pid : QDir(procRoot).entryList(QDir::Dirs | QDir::NoDotAndDotDot)) {
        bool numeric = false;
        pid.toUInt(&numeric);
        if (!numeric) {
            continue;
        }
        const QString base = procRoot + '/' + pid;
        for (const QString& fd : QDir(base + QStringLiteral("/fd")).entryList(QDir::Files | QDir::System)) {
            if (!QFileInfo(base + QStringLiteral("/fd/") + fd).symLinkTarget().startsWith(QStringLiteral("/dev/dri/"))) {
                continue;
            }
            QFile file(base + QStringLiteral("/fdinfo/") + fd);
            if (!file.open(QIODevice::ReadOnly)) {
                continue; // Processes can exit, or belong to another user.
            }
            QHash<QByteArray, QByteArray> fields;
            for (const QByteArray& line : file.readAll().split('\n')) {
                const auto colon = line.indexOf(':');
                if (colon > 0) {
                    fields.insert(line.left(colon), line.mid(colon + 1).trimmed());
                }
            }
            if (fields.value("drm-driver") != "i915" || fields.value("drm-pdev").isEmpty()
                || fields.value("drm-client-id").isEmpty()) {
                continue;
            }
            const QByteArray client = fields.value("drm-pdev") + '/' + fields.value("drm-client-id");
            if (seen.contains(client)) {
                continue; // Duplicated/inherited descriptors share the same counters.
            }
            seen.insert(client);
            for (auto it = fields.cbegin(); it != fields.cend(); ++it) {
                if (!it.key().startsWith("drm-engine-") || !it.value().endsWith(" ns")) {
                    continue;
                }
                bool ok = false;
                const quint64 busy = it.value().chopped(3).toULongLong(&ok);
                if (!ok) {
                    continue;
                }
                const QByteArray name = it.key().mid(11);
                const quint64 capacity = std::max(quint64(1), fields.value("drm-engine-capacity-" + name).toULongLong());
                result.insert(client + '/' + name, { fields.value("drm-pdev") + '/' + name, busy, capacity });
            }
        }
    }
    return result;
}

inline qreal percentage(const Snapshot& previous, const Snapshot& current, qint64 elapsedNs) {
    if (elapsedNs <= 0) {
        return 0.0;
    }
    QHash<QByteArray, qreal> engines;
    for (auto it = current.cbegin(); it != current.cend(); ++it) {
        const auto old = previous.constFind(it.key());
        if (old != previous.cend() && it->busy >= old->busy) {
            engines[it->engine] += static_cast<qreal>(it->busy - old->busy)
                / static_cast<qreal>(it->capacity) / static_cast<qreal>(elapsedNs);
        }
    }
    qreal busiest = 0.0;
    for (qreal usage : engines) {
        busiest = std::max(busiest, usage);
    }
    return std::clamp(busiest, 0.0, 1.0);
}

// ponytail: counts accessible i915 clients; system-wide privileged PMU sampling can replace this if needed.
class Sampler {
public:
    Sampler() { m_clock.start(); m_previous = read(); }
    bool available() const { return !m_previous.isEmpty(); }
    bool hasIntegratedGpu() const {
        for (auto it = m_previous.cbegin(); it != m_previous.cend(); ++it) {
            if (it.key().startsWith("0000:00:02.0/")) {
                return true;
            }
        }
        return false;
    }
    qreal sample() {
        const qint64 elapsed = m_clock.nsecsElapsed();
        m_clock.restart();
        Snapshot current = read();
        const qreal usage = percentage(m_previous, current, elapsed);
        m_previous = std::move(current);
        return usage;
    }

private:
    Snapshot m_previous;
    QElapsedTimer m_clock;
};

} // namespace caelestia::services::drmusage
