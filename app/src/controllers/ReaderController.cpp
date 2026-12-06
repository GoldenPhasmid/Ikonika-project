#include "ReaderController.h"

#include "AppBookCloud.h"
#include "AppCards.h"
#include "AppDatabase.h"
#include "AppFreeBooks.h"
#include "AppReaderSettings.h"
#include "AppSyncController.h"
#include "FTPdfDocumentExtractor.h"
#include "FTPdfFile.h"

#include "core/FTBookShelfRepository.h"
#include "core/FTCard.h"
#include "core/FTCardRepository.h"
#include "core/FTCloudBookRepository.h"
#include "core/FTDocumentExtractor.h"
#include "core/FTLanguageDetection.h"
#include "core/FTLog.h"
#include "core/FTReaderRepository.h"

#include <QDesktopServices>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileDialog>
#include <QFileInfo>
#include <QGuiApplication>
#include <QHash>
#include <QImage>
#include <QPainter>
#include <QLocale>
#include <QPdfBookmarkModel>
#include <QPdfDocument>
#include <QPdfSelection>
#include <QRegularExpression>
#include <QSet>
#include <QMetaObject>
#include <QPointer>
#include <QProcess>
#include <QThreadPool>
#include <QUrl>
#include <QWindow>

#include <algorithm>
#include <cmath>
#include <unordered_map>
#include <unordered_set>
#include <utility>

#if defined(Q_OS_ANDROID)
#include <QtCore/qcoreapplication_platform.h>
#include <QtCore/qjnienvironment.h>
#include <QtCore/qjniobject.h>
#elif defined(Q_OS_IOS)
#include "AppIosReader.h"
#include "AppIosShare.h"
#endif

namespace
{
    constexpr int LanguageSamplePages = 24;
    constexpr int CoverHeight = 600;
    constexpr int CoverQuality = 85;
    constexpr int WordsPerPage = 250;
    constexpr qint64 AutoUploadLimitBytes = 15LL * 1024 * 1024;

    QVariantMap ToVariant(const FTReaderDocumentRow& Row)
    {
        QVariantMap Entry;
        Entry[QStringLiteral("id")] = QString::fromStdString(Row.Id);
        Entry[QStringLiteral("title")] = QString::fromStdString(Row.Title);
        Entry[QStringLiteral("format")] = QString::fromStdString(Row.Format);
        Entry[QStringLiteral("path")] = QString::fromStdString(Row.FilePath);
        Entry[QStringLiteral("exists")] = Row.bExists;
        Entry[QStringLiteral("added")] = static_cast<qint64>(Row.AddedDate);
        Entry[QStringLiteral("lastOpened")] = static_cast<qint64>(Row.LastOpenedDate);
        Entry[QStringLiteral("cloudId")] = QString();
        Entry[QStringLiteral("local")] = true;
        Entry[QStringLiteral("progress")] = -1.0;

        return Entry;
    }

    double ProgressOf(const FTReadingPlace& Place)
    {
        if (Place.PositionCount <= 0)
        {
            return -1.0;
        }

        return std::clamp(double(Place.Position + 1) / double(Place.PositionCount), 0.0, 1.0);
    }

    QVariantMap ToVariant(const FTCloudBookRow& Book)
    {
        QVariantMap Entry;
        Entry[QStringLiteral("id")] = QString();
        Entry[QStringLiteral("title")] = QString::fromStdString(Book.Title);
        Entry[QStringLiteral("format")] = QString::fromStdString(Book.Format);
        Entry[QStringLiteral("path")] = QString();
        Entry[QStringLiteral("exists")] = false;
        Entry[QStringLiteral("added")] = static_cast<qint64>(Book.AddedDate);
        Entry[QStringLiteral("lastOpened")] = static_cast<qint64>(Book.LastOpenedDate);
        Entry[QStringLiteral("cloudId")] = QString::fromStdString(Book.Id);
        Entry[QStringLiteral("size")] = static_cast<qint64>(Book.FileSize);
        Entry[QStringLiteral("local")] = false;
        Entry[QStringLiteral("progress")] = ProgressOf(
            FTReadingPlace{Book.LastPosition, Book.LastZoom, Book.LastScrollX, Book.LastScrollY, Book.PositionCount});

        return Entry;
    }

    void FollowCloudTitle(FTReaderDocumentRow& Row, const FTCloudBookRow& Book)
    {
        if (Book.Title.empty() || Book.Title == Row.CloudTitle)
        {
            return;
        }

        FTReaderRepository& Library{AppDatabase::Get().GetReaderLibrary()};

        if (!Row.CloudTitle.empty() && Book.Title != Row.Title)
        {
            if (!Library.RenameDocument(Row.Id, Book.Title))
            {
                qCWarning(LogApp) << "Reader: could not follow the cloud title of" << QString::fromStdString(Row.Id);

                return;
            }

            qCInfo(LogApp) << "Reader: another device renamed" << QString::fromStdString(Row.Title) << "to"
                           << QString::fromStdString(Book.Title);

            Row.Title = Book.Title;
            Row.bTitleEdited = true;
        }

        Library.SetCloudTitle(Row.Id, Book.Title);
        Row.CloudTitle = Book.Title;
    }

    std::optional<std::string> FileNameTitle(const FTReaderDocumentRow& Row)
    {
#if defined(Q_OS_ANDROID)
        Q_UNUSED(Row);

        return std::nullopt;
#else
        if (ParseDocumentFormat(Row.Format) != EFTDocumentFormat::Pdf)
        {
            return std::nullopt;
        }

        const std::string Title{QFileInfo(QString::fromStdString(Row.FilePath)).completeBaseName().toStdString()};

        if (Row.bTitleEdited || Title.empty() || Title == Row.Title || Title == Row.CloudId)
        {
            return std::nullopt;
        }

        return Title;
#endif
    }

    FTReadingPlace ChoosePlace(const FTReaderDocumentRow& Row)
    {
        const FTReadingPlace Local{Row.LastPosition, Row.LastZoom, Row.LastScrollX, Row.LastScrollY,
                                   Row.PositionCount};

        if (Row.CloudId.empty())
        {
            return Local;
        }

        const std::optional<FTCloudBookRow> Book{AppDatabase::Get().GetCloudBooks().FindBook(Row.CloudId)};

        if (!Book.has_value() || Book->LastUpdatedDate <= Row.LastOpenedDate)
        {
            return Local;
        }

        return FTReadingPlace{Book->LastPosition, Book->LastZoom, Book->LastScrollX, Book->LastScrollY,
                              Book->PositionCount > 0 ? Book->PositionCount : Row.PositionCount};
    }

    const std::optional<FTReaderDocument> ExtractDocument(const QString& FilePath,
                                                           EFTDocumentFormat Format)
    {
        const std::string Path = FilePath.toStdString();

        switch (Format)
        {
        case EFTDocumentFormat::Txt:
            return FTTxtDocumentExtractor().Extract(Path);
        case EFTDocumentFormat::Fb2:
            return FTFb2DocumentExtractor().Extract(Path);
        case EFTDocumentFormat::Epub:
            return FTEpubDocumentExtractor().Extract(Path);
        case EFTDocumentFormat::Pdf:
        case EFTDocumentFormat::Unknown:
            return std::nullopt;
        }

        return std::nullopt;
    }

    int64_t CountWords(const QString& Text)
    {
        static const QRegularExpression Spaces(QStringLiteral("\\s+"));

        return Text.split(Spaces, Qt::SkipEmptyParts).size();
    }

    void AddBookmarks(const QPdfBookmarkModel& Model, const QModelIndex& Parent, std::vector<FTReaderChapter>& Chapters)
    {
        for (int Row = 0; Row < Model.rowCount(Parent); ++Row)
        {
            const QModelIndex Index{Model.index(Row, 0, Parent)};

            FTReaderChapter Chapter;
            Chapter.Title = Index.data(static_cast<int>(QPdfBookmarkModel::Role::Title)).toString().simplified().toStdString();
            Chapter.Paragraph = Index.data(static_cast<int>(QPdfBookmarkModel::Role::Page)).toInt();
            Chapter.Level = Index.data(static_cast<int>(QPdfBookmarkModel::Role::Level)).toInt() + 1;
            Chapters.push_back(std::move(Chapter));

            AddBookmarks(Model, Index, Chapters);
        }
    }

    std::optional<FTReaderDocumentDetails> ReadPdfDetails(const QString& FilePath)
    {
        QPdfDocument Document;
        LoadPdfDocument(Document, FilePath);

        if (Document.status() != QPdfDocument::Status::Ready)
        {
            return std::nullopt;
        }

        FTReaderDocumentDetails Details;
        Details.Description = Document.metaData(QPdfDocument::MetaDataField::Subject).toString().simplified().toStdString();
        Details.PageCount = Document.pageCount();

        const int SamplePages{std::min(Document.pageCount(), LanguageSamplePages)};

        std::vector<std::string> Pages;
        Pages.reserve(SamplePages);

        for (int Sample = 0; Sample < SamplePages; ++Sample)
        {
            const int Page{static_cast<int>((Sample + 0.5) * Document.pageCount() / SamplePages)};

            Pages.push_back(Document.getAllText(Page).text().toStdString());
        }

        Details.Language = DetectTextLanguage(Pages);

        QPdfBookmarkModel Bookmarks;
        Bookmarks.setDocument(&Document);
        AddBookmarks(Bookmarks, QModelIndex{}, Details.Chapters);

        return Details;
    }

    void ApplyBookMetadata(FTReaderDocumentDetails& Details, const QString& FilePath)
    {
        const std::optional<FTBookMetadata> Metadata{ReadBookMetadata(FilePath.toStdString())};

        if (!Metadata.has_value())
        {
            return;
        }

        if (Details.Language == UndeterminedLanguage && !Metadata->Language.empty())
        {
            Details.Language = NormalizeLanguageTag(Metadata->Language);
        }

        Details.Description = Metadata->Description;
    }

    FTReaderDocumentDetails BuildDetails(const FTReaderDocument& Document, const QString& FilePath)
    {
        FTReaderDocumentDetails Details;
        Details.Language = DetectTextLanguage(Document.Paragraphs);
        Details.Chapters = Document.Chapters;

        qCInfo(LogApp) << "Reader: detected language" << QString::fromStdString(Details.Language) << "for" << FilePath;

        for (const std::string& Paragraph : Document.Paragraphs)
        {
            Details.WordCount += CountWords(QString::fromStdString(Paragraph));
        }

        ApplyBookMetadata(Details, FilePath);

        return Details;
    }

    FTReaderDocumentDetails BuildSampledDetails(const FTBookSample& Sample, const QString& FilePath)
    {
        FTReaderDocumentDetails Details;
        Details.Language = DetectTextLanguage(Sample.Paragraphs);
        Details.PageCount = static_cast<int64_t>(std::ceil(double(Sample.EstimatedWords) / WordsPerPage));

        qCInfo(LogApp) << "Reader: detected language" << QString::fromStdString(Details.Language) << "for" << FilePath
                       << "from a text sample, about" << Details.PageCount << "pages";

        ApplyBookMetadata(Details, FilePath);

        return Details;
    }

    std::optional<FTReaderDocumentDetails> ReadDocumentDetails(const QString& FilePath, EFTDocumentFormat Format)
    {
        if (Format == EFTDocumentFormat::Pdf)
        {
            return ReadPdfDetails(FilePath);
        }

        const std::optional<FTBookSample> Sample{SampleBookText(FilePath.toStdString())};

        if (!Sample.has_value())
        {
            return std::nullopt;
        }

        return BuildSampledDetails(*Sample, FilePath);
    }

    QVariantMap DetailsToVariant(const QString& Id, const FTReaderDocumentDetails& Details, int64_t Position)
    {
        QVariantList Chapters;
        int Current = 0;

        for (const FTReaderChapter& Chapter : Details.Chapters)
        {
            Chapters.append(QVariantMap{{QStringLiteral("title"), QString::fromStdString(Chapter.Title)},
                                        {QStringLiteral("position"), Chapter.Paragraph},
                                        {QStringLiteral("level"), std::max(0, Chapter.Level - 1)}});

            if (Chapter.Paragraph <= Position)
            {
                Current = static_cast<int>(Chapters.size());
            }
        }

        const QLocale Locale{QString::fromStdString(Details.Language)};
        const QString Language{Details.Language.empty() || Details.Language == UndeterminedLanguage
                                       || Locale.language() == QLocale::C
                                   ? QString()
                                   : QLocale::languageToString(Locale.language())};
        const int64_t Pages{Details.PageCount > 0
                                ? Details.PageCount
                                : static_cast<int64_t>(std::ceil(double(Details.WordCount) / WordsPerPage))};

        return QVariantMap{{QStringLiteral("id"), Id},
                           {QStringLiteral("loading"), false},
                           {QStringLiteral("language"), Language},
                           {QStringLiteral("description"), QString::fromStdString(Details.Description)},
                           {QStringLiteral("pages"), static_cast<qint64>(Pages)},
                           {QStringLiteral("chapters"), Chapters},
                           {QStringLiteral("chapter"), Chapters.isEmpty() ? 0 : std::max(1, Current)}};
    }

    void SaveCover(const QImage& Image, const QString& BasePath)
    {
        if (Image.isNull())
        {
            return;
        }

        QImage Opaque{Image};

        if (Image.hasAlphaChannel())
        {
            Opaque = QImage{Image.size(), QImage::Format_RGB32};
            Opaque.fill(Qt::white);

            QPainter Painter{&Opaque};
            Painter.drawImage(0, 0, Image);
        }

        const QImage Scaled{Opaque.height() > CoverHeight
                                ? Opaque.scaledToHeight(CoverHeight, Qt::SmoothTransformation)
                                : Opaque};

        if (!Scaled.save(BasePath + QStringLiteral(".jpg"), "JPG", CoverQuality))
        {
            qCWarning(LogApp) << "Reader: could not save the cover" << BasePath;
        }
    }

    QString ReadAuthorAndCover(const QString& FilePath, EFTDocumentFormat Format, const QString& CoverBasePath)
    {
        if (Format == EFTDocumentFormat::Pdf)
        {
            QPdfDocument Document;
            LoadPdfDocument(Document, FilePath);

            if (Document.status() != QPdfDocument::Status::Ready || Document.pageCount() == 0)
            {
                return {};
            }

            const QSizeF PageSize{Document.pagePointSize(0)};

            if (PageSize.width() > 0 && PageSize.height() > 0)
            {
                const QSize ImageSize{qRound(CoverHeight * PageSize.width() / PageSize.height()), CoverHeight};
                SaveCover(Document.render(0, ImageSize), CoverBasePath);
            }

            return Document.metaData(QPdfDocument::MetaDataField::Author).toString().simplified();
        }

        const std::optional<FTBookMetadata> Metadata{ReadBookMetadata(FilePath.toStdString())};

        if (!Metadata.has_value())
        {
            return {};
        }

        if (!Metadata->CoverBytes.empty())
        {
            QImage Image;
            Image.loadFromData(QByteArray::fromStdString(Metadata->CoverBytes));
            SaveCover(Image, CoverBasePath);
        }

        return QString::fromStdString(Metadata->Author);
    }

#if defined(Q_OS_ANDROID)
    const char* AndroidBridgeClass = "com/goldenphasmid/ikonika/ReaderFilePicker";
    const char* AndroidWindowClass = "com/goldenphasmid/ikonika/ReaderWindow";
    const char* AndroidKeysClass = "com/goldenphasmid/ikonika/ReaderKeys";

    void AndroidSetWindowState(const char* Method, bool bEnabled)
    {
        QJniObject Activity = QNativeInterface::QAndroidApplication::context();

        QJniObject::callStaticMethod<void>(AndroidWindowClass, Method,
            "(Landroid/content/Context;Z)V", Activity.object<jobject>(),
            static_cast<jboolean>(bEnabled));
    }

    ReaderController* AndroidInstance = nullptr;

    void AndroidNativeOnVolumeKey(JNIEnv*, jclass, jboolean bForward)
    {
        if (AndroidInstance == nullptr)
        {
            return;
        }

        ReaderController* Instance = AndroidInstance;
        const bool bForwardValue = bForward;

        QMetaObject::invokeMethod(Instance, [Instance, bForwardValue]()
        {
            emit Instance->volumePageTurn(bForwardValue);
        }, Qt::QueuedConnection);
    }

    void AndroidNativeOnPicked(JNIEnv*, jclass, jstring Uri, jstring DisplayName)
    {
        if (AndroidInstance == nullptr)
        {
            return;
        }

        const QString UriString = QJniObject(Uri).toString();
        const QString NameString = QJniObject(DisplayName).toString();
        ReaderController* Instance = AndroidInstance;

        QMetaObject::invokeMethod(Instance, [Instance, UriString, NameString]()
        {
            Instance->HandleAndroidPicked(UriString, NameString);
        }, Qt::QueuedConnection);
    }

    void AndroidNativeOnPickFailed(JNIEnv*, jclass, jstring Message)
    {
        if (AndroidInstance == nullptr)
        {
            return;
        }

        const QString Text = QJniObject(Message).toString();
        ReaderController* Instance = AndroidInstance;

        QMetaObject::invokeMethod(Instance, [Instance, Text]()
        {
            Instance->HandleAndroidPickFailed(Text);
        }, Qt::QueuedConnection);
    }
#endif
}

ReaderController::ReaderController(QObject* Parent)
    : QObject(Parent)
    , ReadAloud(ParagraphModel)
{
    AppDatabase::Get().Initialise();

    connect(this, &ReaderController::currentDocumentChanged, this, &ReaderController::currentTitleChanged);

    connect(this, &ReaderController::currentDocumentChanged, this, [this]()
    {
        UpdateBookLanguage();
        ReadAloud.SetTitle(CurrentTitle);

        if (bIsPdf && bReading)
        {
            if (ReadPdfDetailsOnOpen())
            {
                PdfNarration.Clear();
            }
            else
            {
                PdfNarration.Load(CurrentPath);
            }
        }
        else
        {
            PdfNarration.Clear();
        }

        LoadReadAloudPlace();
        ApplyKeepScreenOn(bReading && !bUnreadable);
        UpdateVolumeKeys();

        if (!bReading)
        {
            setFullScreen(false);
        }
    });

    connect(&ReadAloud, &ReaderReadAloud::savedChanged, this, &ReaderController::SaveReadAloudPlace);
    connect(&PdfNarration, &ReaderPdfNarration::changed, this, &ReaderController::OnPdfNarrationChanged);
    connect(&PdfNarration, &ReaderPdfNarration::windowChanged, this, [this]()
    {
        ReadAloud.stop();
        LoadReadAloudPlace();
    });
    ReadAloud.SetParagraphsWanted([this](int Paragraph) { PdfNarration.ExtendAfter(Paragraph); });

    connect(&AppReaderSettings::Get(), &AppReaderSettings::changed, this, [this]()
    {
        UpdateVolumeKeys();

        emit readingSettingsChanged();
    });

    if (AppBookCloud* Cloud = AppBookCloud::GetInstance())
    {
        connect(Cloud, &AppBookCloud::transfersChanged, this, &ReaderController::transfersChanged);
        connect(Cloud, &AppBookCloud::failed, this, &ReaderController::cloudFailed);
        connect(Cloud, &AppBookCloud::libraryChanged, this, &ReaderController::refresh);
        connect(Cloud, &AppBookCloud::availabilityChanged, this, [this]()
        {
            emit cloudAvailabilityChanged();

            refresh();
        });
    }

    if (AppFreeBooks* Free = AppFreeBooks::GetInstance())
    {
        connect(Free, &AppFreeBooks::catalogChanged, this, &ReaderController::refresh);
        connect(Free, &AppFreeBooks::libraryChanged, this, &ReaderController::refresh);
        connect(Free, &AppFreeBooks::transfersChanged, this, &ReaderController::transfersChanged);
        connect(Free, &AppFreeBooks::failed, this, &ReaderController::freeBookFailed);
    }

    if (AppSyncController* Sync = AppSyncController::GetInstance())
    {
        connect(Sync, &AppSyncController::dataMerged, this, &ReaderController::refresh);
        connect(Sync, &AppSyncController::accountChanged, this, &ReaderController::cloudAvailabilityChanged);
    }

    connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, [this](Qt::ApplicationState State)
    {
        if (State != Qt::ApplicationActive)
        {
            SaveCloudPlace();
        }
    });

    connect(qGuiApp, &QCoreApplication::aboutToQuit, this, &ReaderController::SaveCloudPlace);

#if defined(Q_OS_ANDROID)
    AndroidInstance = this;

    static const JNINativeMethod Methods[] = {
        { "nativeOnPicked", "(Ljava/lang/String;Ljava/lang/String;)V",
          reinterpret_cast<void*>(&AndroidNativeOnPicked) },
        { "nativeOnPickFailed", "(Ljava/lang/String;)V",
          reinterpret_cast<void*>(&AndroidNativeOnPickFailed) },
    };

    QJniEnvironment Env;

    if (!Env.registerNativeMethods(AndroidBridgeClass, Methods, 2))
    {
        qCWarning(LogApp) << "Reader: could not register the Android file-picker bridge";
    }

    static const JNINativeMethod KeyMethods[] = {
        { "nativeOnVolumeKey", "(Z)V", reinterpret_cast<void*>(&AndroidNativeOnVolumeKey) },
    };

    if (!Env.registerNativeMethods(AndroidKeysClass, KeyMethods, 1))
    {
        qCWarning(LogApp) << "Reader: could not register the Android volume-key bridge";
    }
#endif
}

ReaderController::~ReaderController()
{
    SaveCloudPlace();
    ApplyKeepScreenOn(false);
    setFullScreen(false);

#if defined(Q_OS_ANDROID)
    QJniObject::callStaticMethod<void>(AndroidKeysClass, "setTurnPages", "(Z)V", jboolean{false});
#endif
}

void ReaderController::UpdateVolumeKeys()
{
#if defined(Q_OS_ANDROID)
    const bool bEnabled = bReading && !bUnreadable && AreVolumeKeysTurningPages();

    QJniObject::callStaticMethod<void>(AndroidKeysClass, "setTurnPages", "(Z)V",
                                       static_cast<jboolean>(bEnabled));
#endif
}

void ReaderController::openExternal(const QString& FilePath, const QString& DisplayName)
{
    qCInfo(LogApp) << "Reader: opening a book handed over by another app:" << DisplayName;

    OpenFile(FilePath, DisplayName);
}

void ReaderController::ApplyKeepScreenOn(bool bEnabled)
{
    if (bKeepScreenOn == bEnabled)
    {
        return;
    }

    bKeepScreenOn = bEnabled;

    qCInfo(LogApp) << "Reader: keep screen on" << bEnabled;

#if defined(Q_OS_ANDROID)
    AndroidSetWindowState("setKeepScreenOn", bEnabled);
#elif defined(Q_OS_IOS)
    AppIosReader::SetKeepScreenOn(bEnabled);
#endif
}

void ReaderController::setFullScreen(bool bEnabled)
{
    if (bFullScreen == bEnabled)
    {
        return;
    }

    bFullScreen = bEnabled;

#if defined(Q_OS_ANDROID)
    AndroidSetWindowState("setImmersive", bEnabled);
#endif

    emit fullScreenChanged();
}

bool ReaderController::IsCloudAvailable() const
{
    AppBookCloud* Cloud = AppBookCloud::GetInstance();

    return Cloud != nullptr && Cloud->IsAvailable();
}

QVariantMap ReaderController::GetTransfers() const
{
    AppBookCloud* Cloud = AppBookCloud::GetInstance();

    return Cloud != nullptr ? Cloud->GetTransfers() : QVariantMap();
}

bool ReaderController::IsFullScreen() const
{
    return bFullScreen;
}

int ReaderController::GetTextSize() const
{
    return AppReaderSettings::Get().GetTextSize();
}

void ReaderController::SetTextSize(int Value)
{
    AppReaderSettings::Get().SetTextSize(Value);
}

int ReaderController::GetLineSpacing() const
{
    return AppReaderSettings::Get().GetLineSpacing();
}

void ReaderController::SetLineSpacing(int Value)
{
    AppReaderSettings::Get().SetLineSpacing(Value);
}

int ReaderController::GetTextMargin() const
{
    return AppReaderSettings::Get().GetTextMargin();
}

void ReaderController::SetTextMargin(int Value)
{
    AppReaderSettings::Get().SetTextMargin(Value);
}

QString ReaderController::GetPageTone() const
{
    return AppReaderSettings::Get().GetPageTone();
}

void ReaderController::SetPageTone(const QString& Value)
{
    AppReaderSettings::Get().SetPageTone(Value);
}

bool ReaderController::IsCropMargins() const
{
    return AppReaderSettings::Get().IsCropMargins();
}

void ReaderController::SetCropMargins(bool bValue)
{
    AppReaderSettings::Get().SetCropMargins(bValue);
}

bool ReaderController::AreVolumeKeysTurningPages() const
{
    return AppReaderSettings::Get().AreVolumeKeysTurningPages();
}

void ReaderController::SetVolumeKeysTurnPages(bool bValue)
{
    AppReaderSettings::Get().SetVolumeKeysTurnPages(bValue);
}

void ReaderController::refresh()
{
    if (!AppDatabase::Get().IsReady())
    {
        return;
    }

    if (AppBookCloud* Cloud = AppBookCloud::GetInstance())
    {
        Cloud->UnlinkDeletedBooks();
    }

    std::unordered_map<std::string, FTCloudBookRow> CloudBooks;

    for (FTCloudBookRow& Book : AppDatabase::Get().GetCloudBooks().ListBooks())
    {
        CloudBooks.emplace(Book.Id, std::move(Book));
    }

    FTBookShelfRepository& Shelf{AppDatabase::Get().GetBookShelf()};
    std::unordered_set<std::string> Favorites{Shelf.ListFavorites()};
    std::vector<FTBookCollectionMember> Members{Shelf.ListMembers()};

    const AppFreeBooks* Free{AppFreeBooks::GetInstance()};

    QHash<QString, const FTCatalogBook*> CatalogByPath;

    if (Free != nullptr && Free->IsAvailable())
    {
        for (const FTCatalogBook& Book : Free->GetCatalog()->Books)
        {
            CatalogByPath.insert(Free->GetBookPath(Book), &Book);
        }
    }

    const QHash<QString, QString> Covers{ListCovers()};

    std::vector<QVariantMap> Entries;
    std::unordered_set<std::string> Linked;
    std::vector<FTPendingBookMetadata> PendingMetadata;

    for (FTReaderDocumentRow Row : AppDatabase::Get().GetReaderLibrary().ListDocuments())
    {
        if (const auto CloudBook{CloudBooks.find(Row.CloudId)}; CloudBook != CloudBooks.end())
        {
            FollowCloudTitle(Row, CloudBook->second);
        }

        if (const std::optional<std::string> Renamed{FileNameTitle(Row)})
        {
            AppDatabase::Get().GetReaderLibrary().SetTitle(Row.Id, *Renamed);
            Row.Title = *Renamed;
        }

        QVariantMap Entry{ToVariant(Row)};
        const auto Book{CloudBooks.find(Row.CloudId)};
        const QString AbsolutePath{QFileInfo(QString::fromStdString(Row.FilePath)).absoluteFilePath()};
        const FTCatalogBook* Catalog{CatalogByPath.value(AbsolutePath, nullptr)};
        const bool bLinked{!Row.CloudId.empty() && Book != CloudBooks.end()};

        Entry[QStringLiteral("progress")] = ProgressOf(ChoosePlace(Row));
        Entry[QStringLiteral("free")] = Free != nullptr && Free->OwnsFile(QString::fromStdString(Row.FilePath));
        Entry[QStringLiteral("level")] = Catalog != nullptr ? QString::fromStdString(Catalog->Level) : QString();
        Entry[QStringLiteral("size")] = Row.bExists ? static_cast<qint64>(QFileInfo(AbsolutePath).size()) : qint64{0};
        Entry[QStringLiteral("cover")] = Covers.value(QString::fromStdString(Row.Id));

        std::string Key{"local:" + Row.Id};
        std::string Author{Row.Author};

        if (Catalog != nullptr)
        {
            Entry[QStringLiteral("freeId")] = QString::fromStdString(Catalog->Id);
            Key = "free:" + Catalog->Id;
            Author = Catalog->Author;
        }

        if (bLinked)
        {
            Entry[QStringLiteral("cloudId")] = QString::fromStdString(Row.CloudId);
            Entry[QStringLiteral("added")] =
                static_cast<qint64>(std::min(Row.AddedDate, Book->second.AddedDate));
            Entry[QStringLiteral("lastOpened")] =
                static_cast<qint64>(std::max(Row.LastOpenedDate, Book->second.LastOpenedDate));
            Linked.insert(Row.CloudId);

            const std::string CloudKey{"cloud:" + Row.CloudId};
            const bool bMarked{Favorites.contains(Key)
                               || std::any_of(Members.begin(), Members.end(), [&Key](const FTBookCollectionMember& Member)
                                  {
                                      return Member.BookKey == Key;
                                  })};

            if (bMarked && Shelf.RenameBookKey(Key, CloudKey))
            {
                Favorites = Shelf.ListFavorites();
                Members = Shelf.ListMembers();
            }

            Key = CloudKey;

            if (Author.empty())
            {
                Author = Book->second.Author;
            }
        }

        Entry[QStringLiteral("key")] = QString::fromStdString(Key);
        Entry[QStringLiteral("author")] = QString::fromStdString(Author);

        if (Row.bExists && !Row.bMetadataRead)
        {
            const bool bNeedsDetails{!AppDatabase::Get().GetReaderLibrary().FindDetails(Row.Id).has_value()};
            const EFTDocumentFormat StoredFormat{ParseDocumentFormat(Row.Format)};
            const EFTDocumentFormat Format{StoredFormat == EFTDocumentFormat::Unknown
                                               ? DetectDocumentFormat(Row.FilePath)
                                               : StoredFormat};
            PendingMetadata.push_back({QString::fromStdString(Row.Id), QString::fromStdString(Row.FilePath),
                                       Format, bNeedsDetails});
        }

        Entries.push_back(std::move(Entry));
    }

    for (const auto& [Id, Book] : CloudBooks)
    {
        if (!Linked.contains(Id))
        {
            QVariantMap Entry{ToVariant(Book)};
            Entry[QStringLiteral("key")] = QString::fromStdString("cloud:" + Id);
            Entry[QStringLiteral("author")] = QString::fromStdString(Book.Author);
            Entry[QStringLiteral("cover")] = QString();
            Entries.push_back(std::move(Entry));
        }
    }

    std::stable_sort(Entries.begin(), Entries.end(), [](const QVariantMap& Left, const QVariantMap& Right)
    {
        return Left.value(QStringLiteral("lastOpened")).toLongLong()
             > Right.value(QStringLiteral("lastOpened")).toLongLong();
    });

    QHash<QString, QStringList> CollectionsByKey;

    for (const FTBookCollectionMember& Member : Members)
    {
        CollectionsByKey[QString::fromStdString(Member.BookKey)].append(QString::fromStdString(Member.CollectionId));
    }

    const std::unordered_map<std::string, int> CardCounts{Shelf.CountBookCards()};

    const auto Mark = [&Favorites, &CollectionsByKey, &CardCounts](QVariantMap& Entry)
    {
        const QString Key{Entry.value(QStringLiteral("key")).toString()};
        const auto Count{CardCounts.find(Key.toStdString())};

        Entry[QStringLiteral("addedWords")] = Count != CardCounts.end() ? Count->second : 0;
        Entry[QStringLiteral("favorite")] = Favorites.contains(Key.toStdString());
        Entry[QStringLiteral("collections")] = CollectionsByKey.value(Key);
        Entry[QStringLiteral("finished")] = Entry.value(QStringLiteral("progress")).toDouble() >= 1.0;
    };

    Documents.clear();

    for (QVariantMap& Entry : Entries)
    {
        Mark(Entry);
        Documents.append(Entry);
    }

    FreeBooks.clear();

    if (Free != nullptr && Free->IsAvailable())
    {
        QHash<QString, QVariantMap> ByPath;

        for (const QVariantMap& Entry : Entries)
        {
            ByPath.insert(QFileInfo(Entry.value(QStringLiteral("path")).toString()).absoluteFilePath(), Entry);
        }

        for (const FTCatalogBook& Book : Free->GetCatalog()->Books)
        {
            const auto Downloaded{ByPath.constFind(Free->GetBookPath(Book))};

            QVariantMap Entry;

            if (Downloaded != ByPath.cend() && Downloaded.value().value(QStringLiteral("exists")).toBool())
            {
                Entry = Downloaded.value();
            }
            else
            {
                Entry[QStringLiteral("id")] = QString();
                Entry[QStringLiteral("title")] = QString::fromStdString(Book.Title);
                Entry[QStringLiteral("format")] = QString::fromLatin1(DocumentFormatName(Book.GetFormat()));
                Entry[QStringLiteral("exists")] = false;
                Entry[QStringLiteral("cloudId")] = QString();
                Entry[QStringLiteral("local")] = false;
                Entry[QStringLiteral("progress")] = -1.0;
                Entry[QStringLiteral("added")] = qint64{0};
                Entry[QStringLiteral("lastOpened")] = qint64{0};
                Entry[QStringLiteral("cover")] = QString();
            }

            Entry[QStringLiteral("freeId")] = QString::fromStdString(Book.Id);
            Entry[QStringLiteral("key")] = QString::fromStdString("free:" + Book.Id);
            Entry[QStringLiteral("author")] = QString::fromStdString(Book.Author);
            Entry[QStringLiteral("level")] = QString::fromStdString(Book.Level);
            Entry[QStringLiteral("size")] = static_cast<qint64>(Book.Bytes);
            Mark(Entry);

            FreeBooks.append(Entry);
        }
    }

    Collections.clear();

    for (const FTBookCollectionRow& Row : Shelf.ListCollections())
    {
        const QString Id{QString::fromStdString(Row.Id)};
        int Count = 0;

        for (const QVariant& Entry : std::as_const(Documents))
        {
            Count += Entry.toMap().value(QStringLiteral("collections")).toStringList().contains(Id) ? 1 : 0;
        }

        Collections.append(QVariantMap{{QStringLiteral("id"), Id},
                                       {QStringLiteral("name"), QString::fromStdString(Row.Name)},
                                       {QStringLiteral("colour"), Row.Colour},
                                       {QStringLiteral("count"), Count}});
    }

    emit documentsChanged();

    ReadMetadata(std::move(PendingMetadata));
}

QString ReaderController::GetCoversDirectory() const
{
    const QString DatabasePath{AppDatabase::Get().GetFilePath()};

    if (DatabasePath.isEmpty())
    {
        return {};
    }

    return QFileInfo(DatabasePath).absolutePath() + QStringLiteral("/Covers");
}

QHash<QString, QString> ReaderController::ListCovers() const
{
    QHash<QString, QString> Result;
    const QString Directory{GetCoversDirectory()};

    if (Directory.isEmpty())
    {
        return Result;
    }

    const QFileInfoList Files{QDir(Directory).entryInfoList(QDir::Files)};

    for (const QFileInfo& File : Files)
    {
        Result.insert(File.completeBaseName(), QUrl::fromLocalFile(File.absoluteFilePath()).toString());
    }

    return Result;
}

void ReaderController::ReadMetadata(std::vector<FTPendingBookMetadata> Pending)
{
    if (Pending.empty() || bReadingMetadata)
    {
        return;
    }

    const QString Directory{GetCoversDirectory()};

    if (Directory.isEmpty() || !QDir().mkpath(Directory))
    {
        qCWarning(LogApp) << "Reader: no folder for book covers at" << Directory;

        ReleaseImportUploads(true);

        return;
    }

    bReadingMetadata = true;

    qCInfo(LogApp) << "Reader: reading the author, cover and details of" << Pending.size() << "books";

    QPointer<ReaderController> Self{this};

    QThreadPool::globalInstance()->start([Self, Pending = std::move(Pending), Directory]()
    {
        QVariantMap Authors;
        std::unordered_map<std::string, FTReaderDocumentDetails> DetailsById;

        for (const FTPendingBookMetadata& Entry : Pending)
        {
            Authors.insert(Entry.Id, ReadAuthorAndCover(Entry.FilePath, Entry.Format,
                                                       Directory + QLatin1Char('/') + Entry.Id));

            if (!Entry.bNeedsDetails)
            {
                continue;
            }

            const std::optional<FTReaderDocumentDetails> Read{ReadDocumentDetails(Entry.FilePath, Entry.Format)};

            if (!Read.has_value())
            {
                qCWarning(LogApp) << "Reader: could not read the details of" << Entry.Id << "after import";

                continue;
            }

            DetailsById.emplace(Entry.Id.toStdString(), *Read);
        }

        QMetaObject::invokeMethod(qGuiApp, [Self, Authors, DetailsById]()
        {
            if (Self.isNull())
            {
                return;
            }

            for (auto Iterator = Authors.cbegin(); Iterator != Authors.cend(); ++Iterator)
            {
                if (!AppDatabase::Get().GetReaderLibrary().SetMetadata(Iterator.key().toStdString(),
                                                                       Iterator.value().toString().toStdString()))
                {
                    qCWarning(LogApp) << "Reader: could not record the author of" << Iterator.key();
                }
            }

            for (const auto& [Id, Read] : DetailsById)
            {
                if (!AppDatabase::Get().GetReaderLibrary().SetDetails(Id, Read))
                {
                    qCWarning(LogApp) << "Reader: could not record the details of" << QString::fromStdString(Id)
                                      << ":" << QString::fromStdString(AppDatabase::Get().GetReaderLibrary().GetLastError());
                }
            }

            Self->bReadingMetadata = false;
            Self->ReleaseImportUploads(false);
            Self->refresh();
        }, Qt::QueuedConnection);
    });
}

void ReaderController::setFavorite(const QString& Key, bool bFavorite)
{
    if (!AppDatabase::Get().GetBookShelf().SetFavorite(Key.toStdString(), bFavorite))
    {
        qCWarning(LogApp) << "Reader: could not change the favourite mark of" << Key << ":"
                          << AppDatabase::Get().GetBookShelf().GetLastError();

        return;
    }

    qCInfo(LogApp) << "Reader: favourite" << Key << "->" << bFavorite;

    refresh();
}

QString ReaderController::createCollection(const QString& Name, int Colour)
{
    const std::optional<std::string> Id{AppDatabase::Get().GetBookShelf().CreateCollection(
        Name.simplified().toStdString(), Colour)};

    if (!Id.has_value())
    {
        qCWarning(LogApp) << "Reader: could not create the collection" << Name << ":"
                          << AppDatabase::Get().GetBookShelf().GetLastError();

        return {};
    }

    qCInfo(LogApp) << "Reader: created the collection" << Name;

    refresh();

    return QString::fromStdString(*Id);
}

void ReaderController::renameCollection(const QString& Id, const QString& Name)
{
    if (!AppDatabase::Get().GetBookShelf().RenameCollection(Id.toStdString(), Name.simplified().toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not rename the collection" << Id << ":"
                          << AppDatabase::Get().GetBookShelf().GetLastError();

        return;
    }

    qCInfo(LogApp) << "Reader: renamed the collection" << Id << "to" << Name;

    refresh();
}

void ReaderController::deleteCollection(const QString& Id)
{
    if (!AppDatabase::Get().GetBookShelf().DeleteCollection(Id.toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not delete the collection" << Id << ":"
                          << AppDatabase::Get().GetBookShelf().GetLastError();

        return;
    }

    qCInfo(LogApp) << "Reader: deleted the collection" << Id;

    refresh();
}

void ReaderController::addToCollection(const QString& CollectionId, const QString& Key)
{
    if (!AppDatabase::Get().GetBookShelf().AddToCollection(CollectionId.toStdString(), Key.toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not add" << Key << "to the collection" << CollectionId << ":"
                          << AppDatabase::Get().GetBookShelf().GetLastError();

        return;
    }

    qCInfo(LogApp) << "Reader: added" << Key << "to the collection" << CollectionId;

    refresh();
}

void ReaderController::removeFromCollection(const QString& CollectionId, const QString& Key)
{
    if (!AppDatabase::Get().GetBookShelf().RemoveFromCollection(CollectionId.toStdString(), Key.toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not remove" << Key << "from the collection" << CollectionId << ":"
                          << AppDatabase::Get().GetBookShelf().GetLastError();

        return;
    }

    qCInfo(LogApp) << "Reader: removed" << Key << "from the collection" << CollectionId;

    refresh();
}

QVariantList ReaderController::GetCollections() const
{
    return Collections;
}

bool ReaderController::pickAndOpen()
{
#if defined(Q_OS_ANDROID)
    PendingLocateId.clear();
    AndroidPickAndOpen();

    return false;
#elif defined(Q_OS_IOS)
    AppIosReader::PickDocument([Controller = QPointer<ReaderController>(this)](const QString& PickedPath)
    {
        if (Controller)
        {
            Controller->HandleIosPicked(PickedPath);
        }
    });

    return false;
#else
    const QString Path = QFileDialog::getOpenFileName(
        nullptr, tr("Open a book"),
        QString(), tr("Books (*.pdf *.epub *.fb2 *.txt);;All files (*.*)"));

    if (Path.isEmpty())
    {
        return false;
    }

    OpenFile(Path);

    return bReading;
#endif
}

#if defined(Q_OS_ANDROID)
void ReaderController::AndroidPickAndOpen()
{
    QJniObject Activity = QNativeInterface::QAndroidApplication::context();

    QJniObject::callStaticMethod<void>(AndroidBridgeClass, "pickDocument",
        "(Landroid/app/Activity;)V", Activity.object<jobject>());
}

void ReaderController::AndroidOfferDocument(const char* Method, const QString& Location)
{
    QJniObject Activity = QNativeInterface::QAndroidApplication::context();
    QJniObject LocationJni = QJniObject::fromString(Location);

    QJniObject::callStaticMethod<void>(AndroidBridgeClass, Method,
        "(Landroid/app/Activity;Ljava/lang/String;)V", Activity.object<jobject>(),
        LocationJni.object<jstring>());
}

void ReaderController::HandleAndroidPicked(const QString& Uri, const QString& DisplayName)
{
    if (!PendingLocateId.isEmpty())
    {
        const QString Id{PendingLocateId};

        PendingLocateId.clear();
        ApplyLocated(Id, Uri, DisplayName);

        return;
    }

    OpenFile(Uri, DisplayName);
}

void ReaderController::HandleAndroidPickFailed(const QString& Message)
{
    PendingLocateId.clear();

    if (!Message.isEmpty())
    {
        qCWarning(LogApp) << "Reader: Android file pick failed:" << Message;
    }
}
#endif

#if defined(Q_OS_IOS)
void ReaderController::HandleIosPicked(const QString& PickedPath)
{
    const QString Kept{AppIosReader::KeepBook(PickedPath, true)};

    if (Kept.isEmpty())
    {
        return;
    }

    OpenFile(Kept);
}
#endif

bool ReaderController::openPath(const QString& FilePath)
{
    const QString Local = QUrl(FilePath).isLocalFile()
                        ? QUrl(FilePath).toLocalFile()
                        : FilePath;

    if (!QFileInfo::exists(Local))
    {
        qCWarning(LogApp) << "Reader: no such file" << Local;

        return false;
    }

    OpenFile(Local);

    return bReading;
}

bool ReaderController::openDocument(const QString& Id)
{
    if (!AppDatabase::Get().IsReady())
    {
        return false;
    }

    const std::string IdStd = Id.toStdString();

    if (const std::optional<FTReaderDocumentRow> Found{AppDatabase::Get().GetReaderLibrary().FindDocument(IdStd)})
    {
        const FTReaderDocumentRow& Row{*Found};
        const FTReadingPlace Place{ChoosePlace(Row)};

        if (Place.Position != Row.LastPosition)
        {
            qCInfo(LogApp) << "Reader: opening" << QString::fromStdString(Row.Title)
                           << "where another device left it, at" << Place.Position;
        }

        CurrentPositionCount = static_cast<int>(Place.PositionCount);

        AppDatabase::Get().GetReaderLibrary().TouchDocument(IdStd);

        if (!Row.bExists)
        {
            ++PendingGeneration;
            CurrentId = QString::fromStdString(Row.Id);
            CurrentCloudId.clear();
            CurrentTitle = QString::fromStdString(Row.Title);
            CurrentPath.clear();
            CurrentPosition = 0;
            CurrentZoom = 0.0;
            CurrentScroll = QPointF();
            ParagraphModel.Clear();
            Chapters.clear();
            bIsPdf = false;
            bReading = false;
            bLoading = false;
            bUnreadable = false;

            emit currentDocumentChanged();

            qCWarning(LogApp) << "Reader: document missing from disk"
                              << QString::fromStdString(Row.FilePath);

            return false;
        }

        if (ParseDocumentFormat(Row.Format) == EFTDocumentFormat::Pdf)
        {
            ++PendingGeneration;
            CurrentId = QString::fromStdString(Row.Id);
            CurrentCloudId = QString::fromStdString(Row.CloudId);
            CurrentTitle = QString::fromStdString(Row.Title);
            CurrentPath = QString::fromStdString(Row.FilePath);
            CurrentPosition = static_cast<int>(Place.Position);
            CurrentZoom = Place.Zoom;
            CurrentScroll = QPointF(Place.ScrollX, Place.ScrollY);
            ParagraphModel.Clear();
            Chapters.clear();
            bIsPdf = true;
            bReading = true;
            bLoading = false;
            bUnreadable = false;

            emit currentDocumentChanged();

#if defined(Q_OS_ANDROID)
            if (!Row.bTitleEdited)
            {
                RenamePdfFromItsTitleInBackground(Row);
            }
#endif

            return true;
        }

        ++PendingGeneration;
        const quint64 Generation = PendingGeneration;

        CurrentId = QString::fromStdString(Row.Id);
        CurrentCloudId = QString::fromStdString(Row.CloudId);
        CurrentTitle = QString::fromStdString(Row.Title);
        CurrentPath = QString::fromStdString(Row.FilePath);
        CurrentPosition = static_cast<int>(Place.Position);
        CurrentZoom = Place.Zoom;
        CurrentScroll = QPointF(Place.ScrollX, Place.ScrollY);
        ParagraphModel.Clear();
        Chapters.clear();
        bIsPdf = false;
        bReading = true;
        bLoading = true;
        bUnreadable = false;

        emit currentDocumentChanged();

        StartReflowLoad(Generation, QString::fromStdString(Row.FilePath),
                        ParseDocumentFormat(Row.Format), false);

        return true;
    }

    qCWarning(LogApp) << "Reader: document not in the library" << Id;

    return false;
}

bool ReaderController::openDocumentAt(const QString& Id, int Position)
{
    if (!AppDatabase::Get().IsReady())
    {
        return false;
    }

    const std::string IdStd{Id.toStdString()};

    if (!AppDatabase::Get().GetReaderLibrary().SetPosition(IdStd, std::max(0, Position))
        || !AppDatabase::Get().GetReaderLibrary().TouchDocument(IdStd))
    {
        qCWarning(LogApp) << "Reader: could not move" << Id << "to" << Position << ":"
                          << QString::fromStdString(AppDatabase::Get().GetReaderLibrary().GetLastError());

        return false;
    }

    qCInfo(LogApp) << "Reader: opening" << Id << "at" << Position;

    return openDocument(Id);
}

void ReaderController::renameDocument(const QString& Id, const QString& Title)
{
    const QString Name{Title.simplified()};

    if (Name.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    const std::optional<FTReaderDocumentRow> Row{AppDatabase::Get().GetReaderLibrary().FindDocument(Id.toStdString())};

    if (!Row.has_value())
    {
        qCWarning(LogApp) << "Reader: cannot rename a book not in the library" << Id;

        return;
    }

    if (!AppDatabase::Get().GetReaderLibrary().RenameDocument(Row->Id, Name.toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not rename" << Id << ":"
                          << QString::fromStdString(AppDatabase::Get().GetReaderLibrary().GetLastError());

        return;
    }

    if (!Row->CloudId.empty())
    {
        if (AppDatabase::Get().GetCloudBooks().SetTitle(Row->CloudId, Name.toStdString()))
        {
            AppDatabase::Get().GetReaderLibrary().SetCloudTitle(Row->Id, Name.toStdString());
        }
        else
        {
            qCWarning(LogApp) << "Reader: could not rename the cloud copy of" << Id << ":"
                              << QString::fromStdString(AppDatabase::Get().GetCloudBooks().GetLastError());
        }
    }

    qCInfo(LogApp) << "Reader: renamed" << Id << "to" << Name;

    if (CurrentId == Id)
    {
        CurrentTitle = Name;
        ReadAloud.SetTitle(CurrentTitle);

        emit currentDocumentChanged();
    }

    refresh();
}

void ReaderController::loadDetails(const QString& Id)
{
    DetailsId = Id;

    const std::optional<FTReaderDocumentRow> Row{AppDatabase::Get().IsReady()
                                                     ? AppDatabase::Get().GetReaderLibrary().FindDocument(Id.toStdString())
                                                     : std::nullopt};

    if (!Row.has_value())
    {
        Details.clear();

        emit detailsChanged();

        return;
    }

    const int64_t Position{ChoosePlace(*Row).Position};

    if (const std::optional<FTReaderDocumentDetails> Stored{AppDatabase::Get().GetReaderLibrary().FindDetails(Row->Id)})
    {
        Details = DetailsToVariant(Id, *Stored, Position);

        emit detailsChanged();

        return;
    }

    Details = QVariantMap{{QStringLiteral("id"), Id}, {QStringLiteral("loading"), Row->bExists}};

    emit detailsChanged();

    if (!Row->bExists)
    {
        return;
    }

    const QString FilePath{QString::fromStdString(Row->FilePath)};
    const EFTDocumentFormat Format{ParseDocumentFormat(Row->Format)};
    QPointer<ReaderController> Self{this};

    qCInfo(LogApp) << "Reader: reading the details of" << Id;

    QThreadPool::globalInstance()->start([Self, Id, FilePath, Format, Position]()
    {
        const std::optional<FTReaderDocumentDetails> Read{ReadDocumentDetails(FilePath, Format)};

        QMetaObject::invokeMethod(qGuiApp, [Self, Id, Read, Position]()
        {
            if (Self.isNull())
            {
                return;
            }

            if (!Read.has_value())
            {
                qCWarning(LogApp) << "Reader: could not read the details of" << Id;
            }
            else if (!AppDatabase::Get().GetReaderLibrary().SetDetails(Id.toStdString(), *Read))
            {
                qCWarning(LogApp) << "Reader: could not record the details of" << Id << ":"
                                  << QString::fromStdString(AppDatabase::Get().GetReaderLibrary().GetLastError());
            }

            if (Self->DetailsId != Id)
            {
                return;
            }

            Self->Details = Read.has_value() ? DetailsToVariant(Id, *Read, Position)
                                             : QVariantMap{{QStringLiteral("id"), Id}, {QStringLiteral("loading"), false}};

            emit Self->detailsChanged();
        }, Qt::QueuedConnection);
    });
}

void ReaderController::RenamePdfFromItsTitleInBackground(const FTReaderDocumentRow& Row)
{
    const QPointer<ReaderController> Self{this};
    const quint64 Generation{PendingGeneration};
    const std::string FilePath{Row.FilePath};
    const std::string Title{Row.Title};
    const std::string Format{Row.Format};

    QThreadPool::globalInstance()->start([Self, Generation, FilePath, Title, Format]()
    {
        const std::optional<FTReaderDocument> Named{FTPdfDocumentExtractor().Extract(FilePath)};

        if (!Named.has_value() || Named->Title.empty() || Named->Title == Title)
        {
            return;
        }

        QMetaObject::invokeMethod(qGuiApp, [Self, Generation, FilePath, Named, Format]()
        {
            if (Self.isNull() || !AppDatabase::Get().IsReady())
            {
                return;
            }

            AppDatabase::Get().GetReaderLibrary().AddDocument(FilePath, Named->Title, Format);

            qCInfo(LogApp) << "Reader: book renamed from its own title:" << QString::fromStdString(Named->Title);

            if (Self->PendingGeneration != Generation)
            {
                return;
            }

            Self->CurrentTitle = QString::fromStdString(Named->Title);
            Self->ReadAloud.SetTitle(Self->CurrentTitle);

            emit Self->currentTitleChanged();
        }, Qt::QueuedConnection);
    });
}

void ReaderController::recordAddedCard(const QString& CardId)
{
    if (!bReading || CurrentId.isEmpty() || CardId.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    QString Key;

    for (const QVariant& Item : Documents)
    {
        const QVariantMap Entry{Item.toMap()};

        if (Entry.value(QStringLiteral("id")).toString() == CurrentId)
        {
            Key = Entry.value(QStringLiteral("key")).toString();

            break;
        }
    }

    if (Key.isEmpty())
    {
        qCWarning(LogApp) << "Reader: no library entry for the open book" << CurrentId << "to record card" << CardId;

        return;
    }

    if (!AppDatabase::Get().GetBookShelf().AddBookCard(Key.toStdString(), CardId.toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not record card" << CardId << "for" << Key << ":"
                          << QString::fromStdString(AppDatabase::Get().GetBookShelf().GetLastError());

        return;
    }

    qCInfo(LogApp) << "Reader: card" << CardId << "added while reading" << Key;

    const std::unordered_map<std::string, int> CardCounts{AppDatabase::Get().GetBookShelf().CountBookCards()};

    const auto Recount = [&CardCounts](QVariantList& Entries)
    {
        for (QVariant& Item : Entries)
        {
            QVariantMap Entry{Item.toMap()};
            const auto Count{CardCounts.find(Entry.value(QStringLiteral("key")).toString().toStdString())};

            Entry[QStringLiteral("addedWords")] = Count != CardCounts.end() ? Count->second : 0;
            Item = Entry;
        }
    };

    Recount(Documents);
    Recount(FreeBooks);

    emit documentsChanged();
}

QVariantList ReaderController::bookWords(const QString& Key) const
{
    if (Key.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return {};
    }

    return AppCards::ListBookWords(Key.toStdString());
}

QVariantMap ReaderController::GetDetails() const
{
    return Details;
}

void ReaderController::closeDocument()
{
    SaveCloudPlace();

    ++PendingGeneration;
    CurrentId.clear();
    CurrentCloudId.clear();
    CurrentPositionCount = 0;
    CurrentTitle.clear();
    CurrentPath.clear();
    CurrentPosition = 0;
    CurrentZoom = 0.0;
    CurrentScroll = QPointF();
    ParagraphModel.Clear();
    Chapters.clear();
    bIsPdf = false;
    bReading = false;
    bLoading = false;
    bUnreadable = false;

    emit currentDocumentChanged();
}

void ReaderController::savePosition(int Position)
{
    CurrentPosition = Position;

    if (CurrentId.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    AppDatabase::Get().GetReaderLibrary().SetPosition(CurrentId.toStdString(), Position);
}

void ReaderController::LoadReadAloudPlace()
{
    std::optional<FTReaderDocumentRow> Row;

    if (!CurrentId.isEmpty() && AppDatabase::Get().IsReady())
    {
        Row = AppDatabase::Get().GetReaderLibrary().FindDocument(CurrentId.toStdString());
    }

    const int Paragraph{Row.has_value() ? static_cast<int>(Row->ReadAloudParagraph) : -1};
    const int Character{Row.has_value() ? static_cast<int>(Row->ReadAloudCharacter) : 0};

    if (!bIsPdf)
    {
        ReadAloud.SetSavedPlace(Paragraph, Character);

        return;
    }

    const std::optional<FTPdfUnitPlace> Place{Paragraph >= 0 && PdfNarration.IsAvailable()
                                                  ? PdfNarration.ToUnitPlace(Paragraph, Character)
                                                  : std::nullopt};

    ReadAloud.SetSavedPlace(Place.has_value() ? Place->Unit : -1,
                            Place.has_value() ? static_cast<int>(Place->Character) : 0);
}

void ReaderController::SaveReadAloudPlace()
{
    if (CurrentId.isEmpty() || ReadAloud.GetSavedParagraph() < 0 || !AppDatabase::Get().IsReady())
    {
        return;
    }

    int Paragraph{ReadAloud.GetSavedParagraph()};
    int Character{ReadAloud.GetSavedCharacter()};

    if (bIsPdf)
    {
        const std::optional<FTPdfPagePlace> Place{PdfNarration.ToPagePlace(Paragraph, Character)};

        if (!Place.has_value())
        {
            return;
        }

        Paragraph = Place->Page;
        Character = static_cast<int>(Place->Character);
    }

    AppDatabase::Get().GetReaderLibrary().SetReadAloudPlace(CurrentId.toStdString(), Paragraph, Character);
}

void ReaderController::OnPdfNarrationChanged()
{
    ReadAloud.UseParagraphs(PdfNarration.GetUnits());
    LoadReadAloudPlace();
}

bool ReaderController::ReadPdfDetailsOnOpen()
{
    if (CurrentId.isEmpty() || !AppDatabase::Get().IsReady()
        || AppDatabase::Get().GetReaderLibrary().FindDetails(CurrentId.toStdString()).has_value())
    {
        return false;
    }

    const QString Id{CurrentId};
    const QString FilePath{CurrentPath};
    const QPointer<ReaderController> Self{this};

    qCInfo(LogApp) << "Reader: reading the details of" << Id << "to learn its language";

    QThreadPool::globalInstance()->start([Self, Id, FilePath]()
    {
        const std::optional<FTReaderDocumentDetails> Read{ReadPdfDetails(FilePath)};

        QMetaObject::invokeMethod(qGuiApp, [Self, Id, FilePath, Read]()
        {
            if (Self.isNull())
            {
                return;
            }

            if (!Read.has_value())
            {
                qCWarning(LogApp) << "Reader: could not read the details of" << Id;
            }
            else if (!AppDatabase::Get().GetReaderLibrary().SetDetails(Id.toStdString(), *Read))
            {
                qCWarning(LogApp) << "Reader: could not record the details of" << Id << ":"
                                  << QString::fromStdString(AppDatabase::Get().GetReaderLibrary().GetLastError());
            }

            if (Self->CurrentId != Id || !Self->bIsPdf || !Self->bReading)
            {
                return;
            }

            Self->UpdateBookLanguage();
            Self->PdfNarration.Load(FilePath);
        }, Qt::QueuedConnection);
    });

    return true;
}

void ReaderController::savePositionCount(int Count)
{
    if (Count <= 0 || Count == CurrentPositionCount || CurrentId.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    CurrentPositionCount = Count;

    AppDatabase::Get().GetReaderLibrary().SetPositionCount(CurrentId.toStdString(), Count);
}

void ReaderController::saveZoom(qreal Zoom)
{
    CurrentZoom = Zoom;

    if (CurrentId.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    AppDatabase::Get().GetReaderLibrary().SetZoom(CurrentId.toStdString(), Zoom);
}

void ReaderController::saveScroll(QPointF Scroll)
{
    CurrentScroll = Scroll;

    if (CurrentId.isEmpty() || !AppDatabase::Get().IsReady())
    {
        return;
    }

    AppDatabase::Get().GetReaderLibrary().SetScroll(CurrentId.toStdString(), Scroll.x(), Scroll.y());
}

void ReaderController::OpenFile(const QString& FilePath, const QString& DisplayName)
{
    if (!AppDatabase::Get().IsReady())
    {
        return;
    }

    const std::string PathStd = FilePath.toStdString();
    const QString NameForDetection = DisplayName.isEmpty() ? FilePath : DisplayName;
    const EFTDocumentFormat Format = DetectDocumentFormat(NameForDetection.toStdString());

    const QString Title = QFileInfo(NameForDetection).completeBaseName();

    const bool bPdf = Format == EFTDocumentFormat::Pdf;

    const std::vector<FTReaderDocumentRow> Existing{AppDatabase::Get().GetReaderLibrary().ListDocuments()};
    const bool bNew{std::none_of(Existing.begin(), Existing.end(), [&PathStd](const FTReaderDocumentRow& Row)
    {
        return Row.FilePath == PathStd;
    })};

    const std::string Id = AppDatabase::Get().GetReaderLibrary()
                               .AddDocument(PathStd,
                                            Title.toStdString(),
                                            DocumentFormatName(Format))
                               .value_or("");

    refresh();

    if (Id.empty())
    {
        qCWarning(LogApp) << "Reader: could not record" << FilePath;

        return;
    }

    if (bNew)
    {
        UploadImported(QString::fromStdString(Id), FilePath, bPdf);
    }

    const std::optional<FTReaderDocumentRow> Recorded{AppDatabase::Get().GetReaderLibrary().FindDocument(Id)};

    CurrentId = QString::fromStdString(Id);
    CurrentCloudId = Recorded.has_value() ? QString::fromStdString(Recorded->CloudId) : QString();
    CurrentPositionCount = Recorded.has_value() ? static_cast<int>(Recorded->PositionCount) : 0;
    CurrentPosition = 0;
    CurrentZoom = 0.0;
    CurrentScroll = QPointF();

    emit importedDocumentOpening();

    if (bPdf)
    {
        CurrentTitle = Title;
        CurrentPath = FilePath;
        ParagraphModel.Clear();
        Chapters.clear();
        bIsPdf = true;
        bReading = true;
        bLoading = false;
        bUnreadable = false;

        emit currentDocumentChanged();

#if defined(Q_OS_ANDROID)
        if (Recorded.has_value() && !Recorded->bTitleEdited)
        {
            RenamePdfFromItsTitleInBackground(*Recorded);
        }
#endif

        return;
    }

    ++PendingGeneration;
    const quint64 Generation = PendingGeneration;

    CurrentTitle = Title;
    CurrentPath = FilePath;
    ParagraphModel.Clear();
    Chapters.clear();
    bIsPdf = false;
    bReading = true;
    bLoading = true;
    bUnreadable = false;

    emit currentDocumentChanged();

    StartReflowLoad(Generation, FilePath, Format, true);
}

void ReaderController::removeDocument(const QString& Id)
{
    if (!AppDatabase::Get().IsReady())
    {
        return;
    }

    const std::optional<FTReaderDocumentRow> Row{AppDatabase::Get().GetReaderLibrary().FindDocument(Id.toStdString())};

    const QString FilePath{Row.has_value() ? QString::fromStdString(Row->FilePath) : QString()};

    if (AppFreeBooks::GetInstance() != nullptr && AppFreeBooks::GetInstance()->OwnsFile(FilePath))
    {
        if (QFile::remove(FilePath))
        {
            qCInfo(LogApp) << "Reader: deleted the free book file" << FilePath;
        }
        else
        {
            qCWarning(LogApp) << "Reader: could not delete the free book file" << FilePath;
        }
    }
    else if (Row.has_value() && AppBookCloud::GetInstance() != nullptr)
    {
        AppBookCloud::GetInstance()->ForgetLocalCopy(*Row);
    }

    AppDatabase::Get().GetReaderLibrary().RemoveDocument(Id.toStdString());

    refresh();
}

void ReaderController::UploadImported(const QString& Id, const QString& FilePath, bool bTitleSettled)
{
    if (!AppReaderSettings::Get().IsUploadingImportedBooks() || !IsCloudAvailable())
    {
        return;
    }

    if (AppFreeBooks::GetInstance() != nullptr && AppFreeBooks::GetInstance()->OwnsFile(FilePath))
    {
        return;
    }

    const qint64 Size{QFileInfo(FilePath).size()};

    if (Size <= 0 || Size > AutoUploadLimitBytes)
    {
        qCInfo(LogApp) << "Reader: not uploading" << FilePath << "on import," << Size << "bytes";

        return;
    }

    qCInfo(LogApp) << "Reader: holding the upload of" << FilePath << "until its title and author are read," << Size
                   << "bytes";

    ImportUploads.insert(Id, FTImportUpload{FilePath, bTitleSettled});

    ReleaseImportUploads(false);
}

void ReaderController::SettleImportTitle(const QString& FilePath)
{
    bool bSettled = false;

    for (auto Iterator = ImportUploads.begin(); Iterator != ImportUploads.end(); ++Iterator)
    {
        if (Iterator->FilePath == FilePath)
        {
            Iterator->bTitleSettled = true;
            bSettled = true;
        }
    }

    if (bSettled)
    {
        ReleaseImportUploads(false);
    }
}

void ReaderController::ReleaseImportUploads(bool bWithoutAuthor)
{
    QStringList Ready;

    for (auto Iterator = ImportUploads.begin(); Iterator != ImportUploads.end();)
    {
        if (!Iterator->bTitleSettled)
        {
            ++Iterator;

            continue;
        }

        const std::optional<FTReaderDocumentRow> Row{
            AppDatabase::Get().GetReaderLibrary().FindDocument(Iterator.key().toStdString())};

        if (Row.has_value() && Row->bExists && !Row->bMetadataRead && !bWithoutAuthor)
        {
            ++Iterator;

            continue;
        }

        if (Row.has_value())
        {
            Ready.append(Iterator.key());
        }

        Iterator = ImportUploads.erase(Iterator);
    }

    for (const QString& Id : std::as_const(Ready))
    {
        qCInfo(LogApp) << "Reader: uploading" << Id << "on import";

        uploadDocument(Id);
    }
}

void ReaderController::uploadDocument(const QString& Id)
{
    if (AppBookCloud* Cloud = AppBookCloud::GetInstance())
    {
        Cloud->Upload(Id);
    }
}

void ReaderController::downloadBook(const QString& CloudId)
{
    if (AppBookCloud* Cloud = AppBookCloud::GetInstance())
    {
        Cloud->Download(CloudId);
    }
}

void ReaderController::deleteCloudBook(const QString& CloudId)
{
    if (AppBookCloud* Cloud = AppBookCloud::GetInstance())
    {
        Cloud->RemoveFromCloud(CloudId);
    }
}

void ReaderController::cancelTransfer(const QString& Key)
{
    if (AppBookCloud* Cloud = AppBookCloud::GetInstance())
    {
        Cloud->Cancel(Key);
    }
}

void ReaderController::SaveCloudPlace()
{
    if (CurrentCloudId.isEmpty() || !bReading || bLoading || bUnreadable || !AppDatabase::Get().IsReady())
    {
        return;
    }

    const std::optional<FTCloudBookRow> Book{AppDatabase::Get().GetCloudBooks().FindBook(CurrentCloudId.toStdString())};
    const FTReadingPlace Place{CurrentPosition, CurrentZoom, CurrentScroll.x(), CurrentScroll.y(),
                               CurrentPositionCount};

    if (!Book.has_value())
    {
        return;
    }

    if (Book->LastPosition == Place.Position && Book->LastZoom == Place.Zoom && Book->LastScrollX == Place.ScrollX
        && Book->LastScrollY == Place.ScrollY && (Place.PositionCount <= 0 || Book->PositionCount == Place.PositionCount))
    {
        return;
    }

    AppDatabase::Get().GetCloudBooks().SetReadingPlace(CurrentCloudId.toStdString(), Place);

    qCInfo(LogApp) << "Reader: saved the place in" << CurrentTitle << "for other devices, at" << CurrentPosition;
}

bool ReaderController::locateDocument(const QString& Id)
{
    if (!AppDatabase::Get().IsReady())
    {
        return false;
    }

    const std::optional<FTReaderDocumentRow> Row{AppDatabase::Get().GetReaderLibrary().FindDocument(Id.toStdString())};

    if (!Row.has_value())
    {
        qCWarning(LogApp) << "Reader: no document to locate" << Id;

        return false;
    }

    qCInfo(LogApp) << "Reader: asking for the file of" << QString::fromStdString(Row->Title);

#if defined(Q_OS_ANDROID)
    PendingLocateId = Id;
    AndroidPickAndOpen();

    return false;
#elif defined(Q_OS_IOS)
    AppIosReader::PickDocument([Controller = QPointer<ReaderController>(this), Id](const QString& PickedPath)
    {
        if (!Controller)
        {
            return;
        }

        const QString Kept{AppIosReader::KeepBook(PickedPath, true)};

        if (!Kept.isEmpty())
        {
            Controller->ApplyLocated(Id, Kept, QString());
        }
    });

    return false;
#else
    const QString Pattern{QStringLiteral("*.") + QString::fromStdString(Row->Format)};
    const QString Path{QFileDialog::getOpenFileName(nullptr, tr("Locate “%1”").arg(QString::fromStdString(Row->Title)),
                                                    QFileInfo(QString::fromStdString(Row->FilePath)).absolutePath(),
                                                    tr("Books (%1)").arg(Pattern))};

    if (Path.isEmpty())
    {
        return false;
    }

    return ApplyLocated(Id, Path, QString());
#endif
}

bool ReaderController::ApplyLocated(const QString& Id, const QString& FilePath, const QString& DisplayName)
{
    FTReaderRepository& Library{AppDatabase::Get().GetReaderLibrary()};
    const std::optional<FTReaderDocumentRow> Row{Library.FindDocument(Id.toStdString())};

    if (!Row.has_value())
    {
        qCWarning(LogApp) << "Reader: the document to locate is gone" << Id;

        return false;
    }

    const QString Title{QString::fromStdString(Row->Title)};
    const QString NameForDetection{DisplayName.isEmpty() ? FilePath : DisplayName};
    const EFTDocumentFormat Expected{ParseDocumentFormat(Row->Format)};

    if (Expected != EFTDocumentFormat::Unknown && DetectDocumentFormat(NameForDetection.toStdString()) != Expected)
    {
        qCWarning(LogApp) << "Reader: picked" << NameForDetection << "for" << Title << "which is"
                          << QString::fromStdString(Row->Format);

        emit locateFailed(tr("Pick the %1 file of this book.").arg(QString::fromStdString(Row->Format)));

        return false;
    }

    if (!Library.SetFilePath(Row->Id, FilePath.toStdString()))
    {
        qCWarning(LogApp) << "Reader: could not point" << Title << "at" << FilePath << ":"
                          << QString::fromStdString(Library.GetLastError());

        emit locateFailed(tr("This file is already in your library."));

        return false;
    }

    qCInfo(LogApp) << "Reader: pointed" << Title << "at" << FilePath;

    refresh();

    emit documentLocated(Id);

    return true;
}

void ReaderController::showOnDevice(const QString& Id)
{
    if (!AppDatabase::Get().IsReady())
    {
        return;
    }

    const std::string IdStd = Id.toStdString();

    for (const FTReaderDocumentRow& Row : AppDatabase::Get().GetReaderLibrary().ListDocuments())
    {
        if (Row.Id != IdStd)
        {
            continue;
        }

        const QString FilePath = QString::fromStdString(Row.FilePath);

#if defined(Q_OS_ANDROID)
        AndroidOfferDocument("showDocument", FilePath);
#elif defined(Q_OS_IOS)
        qCInfo(LogApp) << "Reader: offering the book to other apps:" << FilePath;

        AppIosShare::ShareFile(FilePath);
#elif defined(Q_OS_WIN)
        qCInfo(LogApp) << "Reader: showing in the file manager:" << FilePath;

        QProcess::startDetached(QStringLiteral("explorer.exe"),
                                { QStringLiteral("/select,"), QDir::toNativeSeparators(FilePath) });
#else
        qCInfo(LogApp) << "Reader: opening the folder of" << FilePath;

        QDesktopServices::openUrl(QUrl::fromLocalFile(QFileInfo(FilePath).absolutePath()));
#endif

        return;
    }

    qCWarning(LogApp) << "Reader: cannot show a document that is not in the library" << Id;
}

void ReaderController::exportDocument(const QString& Id)
{
    if (!AppDatabase::Get().IsReady())
    {
        return;
    }

    const std::optional<FTReaderDocumentRow> Row{AppDatabase::Get().GetReaderLibrary().FindDocument(Id.toStdString())};

    if (!Row.has_value())
    {
        qCWarning(LogApp) << "Reader: cannot export a document that is not in the library" << Id;

        return;
    }

    const QString FilePath{QString::fromStdString(Row->FilePath)};

    qCInfo(LogApp) << "Reader: sending the book to another app:" << FilePath;

#if defined(Q_OS_ANDROID)
    AndroidOfferDocument("shareDocument", FilePath);
#elif defined(Q_OS_IOS)
    AppIosShare::ShareFile(FilePath);
#endif
}

void ReaderController::StartReflowLoad(quint64 Generation, const QString& FilePath,
                                       EFTDocumentFormat Format, bool bRecordTitle)
{
    const QPointer<ReaderController> Guard(this);

    QElapsedTimer PipelineTimer;
    PipelineTimer.start();

    const std::optional<FTReaderDocumentDetails> Stored{AppDatabase::Get().IsReady()
                                                            ? AppDatabase::Get().GetReaderLibrary().FindDetails(CurrentId.toStdString())
                                                            : std::nullopt};
    const bool bNeedsDetails{AppDatabase::Get().IsReady()
                             && (!Stored.has_value() || Stored->Language.empty() || Stored->WordCount == 0
                                 || NormalizeLanguageTag(Stored->Language) != Stored->Language)};

    QThreadPool::globalInstance()->start([Guard, Generation, FilePath, Format, bRecordTitle, bNeedsDetails,
                                          PipelineTimer]()
    {
        QElapsedTimer ExtractTimer;
        ExtractTimer.start();

        const std::optional<FTReaderDocument> Extracted = ExtractDocument(FilePath, Format);
        const qint64 ExtractMs = ExtractTimer.elapsed();
        const std::optional<FTReaderDocumentDetails> Details{bNeedsDetails && Extracted.has_value()
                                                                 ? std::optional{BuildDetails(*Extracted, FilePath)}
                                                                 : std::nullopt};

        if (!Guard)
        {
            return;
        }

        QMetaObject::invokeMethod(Guard.data(),
            [Guard, Generation, FilePath, Format, bRecordTitle, Extracted, Details, ExtractMs, PipelineTimer]()
        {
            if (Guard)
            {
                qCDebug(LogApp) << "Reader: opened" << FilePath
                                << "extraction" << ExtractMs << "ms"
                                << "pipeline" << PipelineTimer.elapsed() << "ms"
                                << "paragraphs" << (Extracted.has_value()
                                    ? qsizetype(Extracted->Paragraphs.size()) : qsizetype(0));

                Guard->OnReflowExtracted(Generation, FilePath, Format, bRecordTitle, Extracted, Details);
            }
        }, Qt::QueuedConnection);
    });
}

void ReaderController::OnReflowExtracted(quint64 Generation, const QString& FilePath,
                                         EFTDocumentFormat Format, bool bRecordTitle,
                                         std::optional<FTReaderDocument> Extracted,
                                         const std::optional<FTReaderDocumentDetails>& Details)
{
    if (Generation != PendingGeneration)
    {
        if (bRecordTitle && Extracted.has_value() && !Extracted->Title.empty())
        {
            AppDatabase::Get().GetReaderLibrary().AddDocument(
                FilePath.toStdString(), Extracted->Title, DocumentFormatName(Format));
            refresh();
        }

        if (bRecordTitle)
        {
            SettleImportTitle(FilePath);
        }

        return;
    }

    bLoading = false;

    if (!Extracted.has_value() || Extracted->Paragraphs.empty())
    {
        bReading = true;
        bUnreadable = true;

        emit currentDocumentChanged();

        qCWarning(LogApp) << "Reader: no readable text in" << FilePath;

        SettleImportTitle(FilePath);

        return;
    }

    Chapters.clear();

    for (const FTReaderChapter& Chapter : Extracted->Chapters)
    {
        QVariantMap Entry;
        Entry[QStringLiteral("title")] = QString::fromStdString(Chapter.Title);
        Entry[QStringLiteral("page")] = Chapter.Paragraph;
        Entry[QStringLiteral("level")] = Chapter.Level - 1;
        Chapters.append(Entry);
    }

    Vocabulary.refresh();

    ParagraphModel.SetParagraphs(std::move(Extracted->Paragraphs),
                                 std::move(Extracted->HeadingLevels),
                                 std::move(Extracted->Markup),
                                 std::move(Extracted->Layouts),
                                 std::move(Extracted->Images));
    if (bRecordTitle || CurrentTitle.isEmpty())
    {
        CurrentTitle = QString::fromStdString(Extracted->Title);
    }

    if (bRecordTitle)
    {
        const std::string Id = AppDatabase::Get().GetReaderLibrary().AddDocument(
            FilePath.toStdString(), Extracted->Title, DocumentFormatName(Format)).value_or("");

        if (!Id.empty())
        {
            CurrentId = QString::fromStdString(Id);
        }

        refresh();

        SettleImportTitle(FilePath);
    }

    FTReaderRepository& Library{AppDatabase::Get().GetReaderLibrary()};

    if (Details.has_value() && !Library.SetDetails(CurrentId.toStdString(), *Details))
    {
        qCWarning(LogApp) << "Reader: could not record the details of" << CurrentId << ":"
                          << QString::fromStdString(Library.GetLastError());
    }

    bReading = true;
    bUnreadable = false;

    emit currentDocumentChanged();
}

QVariantList ReaderController::GetDocuments() const
{
    return Documents;
}

QVariantList ReaderController::GetFreeBooks() const
{
    return FreeBooks;
}

QVariantMap ReaderController::GetFreeTransfers() const
{
    if (const AppFreeBooks* Free = AppFreeBooks::GetInstance())
    {
        return Free->GetTransfers();
    }

    return {};
}

void ReaderController::refreshFreeBooks()
{
    if (AppFreeBooks* Free = AppFreeBooks::GetInstance())
    {
        Free->Refresh();
    }
}

void ReaderController::downloadFreeBook(const QString& Id)
{
    if (AppFreeBooks* Free = AppFreeBooks::GetInstance())
    {
        Free->Download(Id);
    }
}

void ReaderController::cancelFreeBook(const QString& Id)
{
    if (AppFreeBooks* Free = AppFreeBooks::GetInstance())
    {
        Free->Cancel(Id);
    }
}

QVariantList ReaderController::GetChapters() const
{
    return Chapters;
}

QString ReaderController::GetCurrentId() const
{
    return CurrentId;
}

QString ReaderController::GetCurrentTitle() const
{
    return CurrentTitle;
}

ReaderBookLanguage* ReaderController::GetBookLanguage()
{
    return &BookLanguage;
}

void ReaderController::UpdateBookLanguage()
{
    BookLanguage.Update(CurrentId);

    const std::string Language{BookLanguage.GetLanguage().toStdString()};

    ReadAloud.SetLanguage(Language);
    Vocabulary.SetLanguage(Language);
}

QString ReaderController::GetCurrentPath() const
{
    return CurrentPath;
}

bool ReaderController::IsPdf() const
{
    return bIsPdf;
}

FTParagraphModel* ReaderController::GetParagraphModel()
{
    return &ParagraphModel;
}

ReaderVocabulary* ReaderController::GetVocabulary()
{
    return &Vocabulary;
}

ReaderReadAloud* ReaderController::GetReadAloud()
{
    return &ReadAloud;
}

ReaderPdfNarration* ReaderController::GetPdfNarration()
{
    return &PdfNarration;
}

bool ReaderController::IsLoading() const
{
    return bLoading;
}

bool ReaderController::IsReading() const
{
    return bReading;
}

bool ReaderController::IsUnreadable() const
{
    return bUnreadable;
}

int ReaderController::GetCurrentPosition() const
{
    return CurrentPosition;
}

qreal ReaderController::GetCurrentZoom() const
{
    return CurrentZoom;
}

QPointF ReaderController::GetCurrentScroll() const
{
    return CurrentScroll;
}
