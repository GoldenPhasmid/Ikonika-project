#include "FTPdfFile.h"

#include "core/FTLog.h"

#include <QFile>
#include <QThreadPool>

#if defined(Q_OS_ANDROID)
#include <QtCore/qcoreapplication_platform.h>
#include <QtCore/qjniobject.h>

#include <unistd.h>
#endif

namespace
{
#if defined(Q_OS_ANDROID)
    int OpenContentDescriptor(const QString& Uri)
    {
        QJniObject Context{QNativeInterface::QAndroidApplication::context()};
        QJniObject Resolver{Context.callObjectMethod("getContentResolver", "()Landroid/content/ContentResolver;")};

        if (!Resolver.isValid())
        {
            return -1;
        }

        QJniObject Parsed{QJniObject::callStaticObjectMethod("android/net/Uri", "parse",
                                                             "(Ljava/lang/String;)Landroid/net/Uri;",
                                                             QJniObject::fromString(Uri).object<jstring>())};
        QJniObject Descriptor{Resolver.callObjectMethod("openFileDescriptor",
                                                        "(Landroid/net/Uri;Ljava/lang/String;)Landroid/os/ParcelFileDescriptor;",
                                                        Parsed.object(),
                                                        QJniObject::fromString(QStringLiteral("r")).object<jstring>())};

        if (!Descriptor.isValid())
        {
            return -1;
        }

        return Descriptor.callMethod<jint>("detachFd");
    }

    bool LoadFromDescriptor(QPdfDocument& Document, const QString& Uri)
    {
        const int Descriptor{OpenContentDescriptor(Uri)};

        if (Descriptor < 0)
        {
            qCWarning(LogApp) << "Reader: could not open a file descriptor for" << Uri;

            return false;
        }

        QFile* const File{new QFile(&Document)};

        if (!File->open(Descriptor, QIODevice::ReadOnly, QFileDevice::AutoCloseHandle))
        {
            qCWarning(LogApp) << "Reader: could not read the file descriptor of" << Uri << File->errorString();

            delete File;
            ::close(Descriptor);

            return false;
        }

        if (File->isSequential())
        {
            qCInfo(LogApp) << "Reader: the provider of" << Uri << "only streams the file";

            delete File;

            return false;
        }

        Document.load(File);

        return true;
    }
#endif
}

QPdfDocument::Error LoadPdfDocument(QPdfDocument& Document, const QString& Path)
{
#if defined(Q_OS_ANDROID)
    if (Path.startsWith(QStringLiteral("content:")) && LoadFromDescriptor(Document, Path))
    {
        return Document.error();
    }
#endif

    return Document.load(Path);
}

void DeletePdfDocumentInBackground(QPdfDocument* Document)
{
    if (!Document)
    {
        return;
    }

    Document->moveToThread(nullptr);

    QThreadPool::globalInstance()->start([Document]()
    {
        delete Document;
    });
}
