#ifndef SELFTEST_H
#define SELFTEST_H

#include <QString>

// Headless API check: logs in, lists views and items, builds media URLs.
// Returns the process exit code (runs its own event loop).
int runSelfTest(const QString &serverUrl, const QString &username, const QString &password,
                const QString &itemId = QString());

#endif // SELFTEST_H