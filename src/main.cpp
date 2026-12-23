#include <QDir>
#include <QFontDatabase>
#include <QGuiApplication>
#include <QIcon>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQuickWindow>
#include <QStyleHints>

int main(int argc, char *argv[]) {
    QGuiApplication app(argc, argv);
    app.setApplicationName("Lenta");
    app.setApplicationDisplayName(QStringLiteral("Лента"));
    app.setApplicationVersion(LENTA_VERSION);
    app.setWindowIcon(QIcon(":/qt/qml/Lenta/installer/lenta.png"));
    app.styleHints()->setColorScheme(Qt::ColorScheme::Dark);

    // второй запуск показывает уже открытое окно
    const QString name = "lenta-" + QString::number(qHash(QDir::homePath() + qEnvironmentVariable("LENTA_DATA"), 0));
    QLocalSocket other;
    other.connectToServer(name);
    if (other.waitForConnected(300)) {
        other.write("show");
        other.waitForBytesWritten(500);
        return 0;
    }
    QLocalServer::removeServer(name);
    QLocalServer door;
    door.listen(name);

    for (const char *f : {"LentaSans-Regular", "LentaSans-Bold", "LentaSans-Black", "NotoSerifDisplay-Italic", "NotoSerifDisplay-BoldItalic"})
        if (QFontDatabase::addApplicationFont(QString(":/qt/qml/Lenta/fonts/%1.ttf").arg(f)) < 0) qWarning("нет шрифта %s", f);

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    engine.loadFromModule("Lenta", "Main");
    QObject::connect(&door, &QLocalServer::newConnection, &app, [&] {
        while (QLocalSocket *s = door.nextPendingConnection()) s->deleteLater();
        if (auto *w = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0))) {
            if (w->visibility() == QWindow::Minimized) w->showNormal();
            w->raise();
            w->requestActivate();
        }
    });
    return app.exec();
}
