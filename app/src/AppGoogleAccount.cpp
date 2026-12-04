#include "AppGoogleAccount.h"

#include "AppCredentialStore.h"
#include "AppGoogleTokenSource.h"
#include "AppPaths.h"

#include "core/FTLog.h"

#include <QCoreApplication>
#include <QDateTime>
#include <QDesktopServices>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QNetworkAccessManager>
#include <QNetworkReply>
#include <QSettings>
#include <QStringList>
#if defined(Q_OS_IOS)
#include "AppIosSignIn.h"

#include <QCryptographicHash>
#include <QRandomGenerator>
#include <QUrlQuery>
#else
#include <QtNetworkAuth/qoauth2authorizationcodeflow.h>
#include <QtNetworkAuth/qoauthhttpserverreplyhandler.h>
#endif

#include <utility>

#if defined(Q_OS_ANDROID)
#include <QtCore/qcoreapplication_platform.h>
#include <QtCore/qjnienvironment.h>
#include <QtCore/qjniobject.h>
#endif

namespace
{
    constexpr int LoopbackPort = 59123;
    constexpr int TokenTimeoutMilliseconds = 30000;
    constexpr int SignInTimeoutMilliseconds = 5 * 60 * 1000;

    const QUrl AuthorizationEndpoint(QStringLiteral("https://accounts.google.com/o/oauth2/v2/auth"));
    const QUrl TokenEndpoint(QStringLiteral("https://oauth2.googleapis.com/token"));
    const QUrl UserInfoEndpoint(QStringLiteral("https://openidconnect.googleapis.com/v1/userinfo"));

    const QString DriveScope = QStringLiteral("https://www.googleapis.com/auth/drive.appdata");
    const QString EmailScope = QStringLiteral("https://www.googleapis.com/auth/userinfo.email");
    const QString ProfileScope = QStringLiteral("https://www.googleapis.com/auth/userinfo.profile");

    const QString AndroidScopes = DriveScope + QStringLiteral(",") + EmailScope
        + QStringLiteral(",") + ProfileScope;

    const QString RetiredSettingsGroup = QStringLiteral("google");

    QStringList CredentialCandidates()
    {
        const QString DataRoot = AppPaths::DataRoot();
        const QString SettingsRoot = QFileInfo(AppPaths::DatabaseFilePath()).absolutePath();
        const QString ApplicationDirectory = QCoreApplication::applicationDirPath();

        QStringList Candidates;
        Candidates << DataRoot + QStringLiteral("/google-oauth.json")
                   << DataRoot + QStringLiteral("/client_secret_*.json")
                   << SettingsRoot + QStringLiteral("/google-oauth.json")
                   << SettingsRoot + QStringLiteral("/client_secret_*.json")
                   << ApplicationDirectory + QStringLiteral("/google-oauth.json")
                   << ApplicationDirectory + QStringLiteral("/client_secret_*.json");

#if defined(PROJECT_ROOT_DIRECTORY) && defined(QT_DEBUG)
        Candidates << QStringLiteral(PROJECT_ROOT_DIRECTORY "/data/google-oauth.json")
                   << QStringLiteral(PROJECT_ROOT_DIRECTORY "/data/client_secret_*.json");
#endif

        return Candidates;
    }

    AppCloudFailure MakeFailure(const QString& Message, AppCloudFailureKind Kind = AppCloudFailureKind::Transient)
    {
        AppCloudFailure Failure;
        Failure.Message = Message;
        Failure.Kind = Kind;

        return Failure;
    }

#if defined(Q_OS_IOS)
    QString MakeRandomText(int Length)
    {
        const QString Alphabet{QStringLiteral("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")};
        QString Text;
        Text.reserve(Length);

        for (int Index = 0; Index < Length; ++Index)
        {
            Text.append(Alphabet.at(QRandomGenerator::system()->bounded(Alphabet.size())));
        }

        return Text;
    }

    QString MakeCallbackScheme(const QString& ClientId)
    {
        const QStringList Parts{ClientId.split(QLatin1Char('.'))};
        QStringList Reversed;

        for (auto It = Parts.crbegin(); It != Parts.crend(); ++It)
        {
            Reversed << *It;
        }

        return Reversed.join(QLatin1Char('.'));
    }
#endif

#if defined(Q_OS_ANDROID)
    constexpr qint64 AndroidTokenLifetimeMilliseconds = 30 * 60 * 1000;

    const char* AndroidBridgeClass = "com/goldenphasmid/ikonika/GoogleAuthorization";

    AppGoogleAccount* AndroidInstance = nullptr;

    void AndroidNativeOnAuthorized(JNIEnv*, jclass, jstring AccessToken)
    {
        if (AndroidInstance == nullptr)
        {
            return;
        }

        const QString Token = QJniObject(AccessToken).toString();
        AppGoogleAccount* Instance = AndroidInstance;

        QMetaObject::invokeMethod(Instance, [Instance, Token]()
        {
            Instance->HandleAndroidAuthorized(Token);
        }, Qt::QueuedConnection);
    }

    void AndroidNativeOnAuthorizationFailed(JNIEnv*, jclass, jstring Message, jboolean Refused)
    {
        if (AndroidInstance == nullptr)
        {
            return;
        }

        const QString Text = QJniObject(Message).toString();
        const bool bRefused = Refused == JNI_TRUE;
        AppGoogleAccount* Instance = AndroidInstance;

        QMetaObject::invokeMethod(Instance, [Instance, Text, bRefused]()
        {
            Instance->HandleAndroidAuthorizationFailed(Text, bRefused);
        }, Qt::QueuedConnection);
    }
#endif
}

AppGoogleAccount::AppGoogleAccount(AppAccountRegistry& Registry, AppCredentialStore& Credentials, QObject* Parent)
    : QObject(Parent)
    , Registry{&Registry}
    , Credentials{&Credentials}
{
    SignInTimeout.setSingleShot(true);
    SignInTimeout.setInterval(SignInTimeoutMilliseconds);

    connect(&SignInTimeout, &QTimer::timeout, this, [this]
            {
                if (bBusy)
                {
                    qCWarning(LogSync) << "The sign-in was never finished in the browser";

                    FailSignIn(tr("Sign-in didn't finish. Try again."));
                }
            });

    if (AppPaths::IsHeadless())
    {
        qCInfo(LogSync) << "Headless sandbox, Google sign-in is off";

        return;
    }

    Network = std::make_unique<QNetworkAccessManager>(this);

#if defined(Q_OS_ANDROID)
    AndroidInstance = this;

    static const JNINativeMethod Methods[] = {
        { "nativeOnAuthorized", "(Ljava/lang/String;)V",
          reinterpret_cast<void*>(&AndroidNativeOnAuthorized) },
        { "nativeOnAuthorizationFailed", "(Ljava/lang/String;Z)V",
          reinterpret_cast<void*>(&AndroidNativeOnAuthorizationFailed) },
    };

    QJniEnvironment Env;

    if (!Env.registerNativeMethods(AndroidBridgeClass, Methods, 2))
    {
        SetLastError(tr("Couldn't start Google sign-in on this device."));

        return;
    }

    bConfigured = true;

    qCInfo(LogSync) << "Android sign-in bridge registered";
#else
#if !defined(Q_OS_IOS)
    if (QSettings().childGroups().contains(RetiredSettingsGroup))
    {
        qCInfo(LogSync) << "Removing the sign-in kept in the shared settings file by an earlier version";

        QSettings().remove(RetiredSettingsGroup);
    }
#endif

    if (!LoadClient())
    {
        return;
    }

    Tokens = std::make_unique<AppGoogleTokenSource>(Registry, Credentials, ClientId, ClientSecret, TokenEndpoint,
                                                    TokenTimeoutMilliseconds);
    bConfigured = true;
#endif
}

AppGoogleAccount::~AppGoogleAccount()
{
#if defined(Q_OS_ANDROID)
    if (AndroidInstance == this)
    {
        AndroidInstance = nullptr;
    }
#endif
}

bool AppGoogleAccount::IsBusy() const
{
    return bBusy;
}

bool AppGoogleAccount::IsConfigured() const
{
    return bConfigured;
}

QString AppGoogleAccount::GetLastError() const
{
    return LastError;
}

void AppGoogleAccount::FetchAccount(const QString& AccessToken, AccountCallback Done)
{
    QNetworkRequest Request(UserInfoEndpoint);
    Request.setRawHeader("Authorization", "Bearer " + AccessToken.toUtf8());
    Request.setTransferTimeout(TokenTimeoutMilliseconds);

    QNetworkReply* Reply = Network->get(Request);

    connect(Reply, &QNetworkReply::finished, this, [Reply, Done]
            {
                Reply->deleteLater();

                if (Reply->error() != QNetworkReply::NoError)
                {
                    qCWarning(LogSync) << "Google did not say whose account this is:" << Reply->errorString();

                    Done(std::nullopt);

                    return;
                }

                const QJsonObject Details = QJsonDocument::fromJson(Reply->readAll()).object();

                AppAccount Account;
                Account.Id = Details.value(QStringLiteral("sub")).toString();
                Account.Email = Details.value(QStringLiteral("email")).toString();
                Account.Name = Details.value(QStringLiteral("name")).toString();

                if (Account.Id.isEmpty())
                {
                    qCWarning(LogSync) << "Google answered without the account id";

                    Done(std::nullopt);

                    return;
                }

                Done(Account);
            });
}

void AppGoogleAccount::FinishSignIn(const QString& AccessToken, const QString& Credential)
{
    FetchAccount(AccessToken, [this, Credential](const std::optional<AppAccount>& Account)
                 {
                     if (!Account.has_value())
                     {
                         FailSignIn(tr("Couldn't verify which Google account signed in. Try again."));

                         return;
                     }

                     qCInfo(LogSync) << "Google signed in" << Account->Email << ", account id" << Account->Id;

                     SignInTimeout.stop();
                     SetBusy(false);
                     SetLastError(QString());

                     emit signedIn(*Account, Credential);
                 });
}

void AppGoogleAccount::FailSignIn(const QString& Message)
{
    SignInTimeout.stop();
    SetBusy(false);
    SetLastError(Message);
}

void AppGoogleAccount::SetBusy(bool bValue)
{
    if (bBusy == bValue)
    {
        return;
    }

    bBusy = bValue;
    emit busyChanged();
}

void AppGoogleAccount::SetLastError(const QString& Message)
{
    if (LastError == Message)
    {
        return;
    }

    LastError = Message;

    if (!Message.isEmpty())
    {
        qCWarning(LogSync) << Message;
    }

    emit errorChanged();
}

#if defined(Q_OS_ANDROID)

void AppGoogleAccount::SignIn(const QString& AccountEmail)
{
    if (!bConfigured || bInteractivePending)
    {
        qCInfo(LogSync) << "Sign-in ignored, configured =" << bConfigured << "pending =" << bInteractivePending;

        return;
    }

    qCInfo(LogSync) << "The user asked to sign in, preselected account" << AccountEmail;

    SetBusy(true);
    SetLastError(QString());

    bInteractivePending = true;
    LoginHint = AccountEmail;

    if (!bSilentPending)
    {
        AndroidAuthorize(false, LoginHint);
    }
}

void AppGoogleAccount::ForgetToken()
{
    InvalidateToken();
    AndroidTokenAccountId.clear();
}

void AppGoogleAccount::RequestToken(TokenCallback Done)
{
    const std::optional<AppAccount> Account{Registry->GetActiveAccount()};

    if (!bConfigured || !Account.has_value())
    {
        Done(MakeFailure(QStringLiteral("no account is signed in")), QString());

        return;
    }

    if (!AndroidToken.isEmpty() && AndroidTokenAccountId == Account->Id
        && QDateTime::currentMSecsSinceEpoch() < AndroidTokenExpiresAt)
    {
        Done(std::nullopt, AndroidToken);

        return;
    }

    Waiting.push_back(std::move(Done));

    if (bSilentPending || bInteractivePending)
    {
        return;
    }

    bSilentPending = true;
    AndroidTokenAccountId = Account->Id;

    AndroidAuthorize(true, Account->Email);
}

void AppGoogleAccount::InvalidateToken()
{
    if (!AndroidToken.isEmpty())
    {
        ClearToken(AndroidToken);
    }

    AndroidToken.clear();
    AndroidTokenExpiresAt = 0;
}

void AppGoogleAccount::ClearToken(const QString& Token)
{
    if (!bConfigured)
    {
        return;
    }

    qCInfo(LogSync) << "Clearing the refused access token from Play services";

    QJniObject Activity = QNativeInterface::QAndroidApplication::context();
    QJniObject JniToken = QJniObject::fromString(Token);

    QJniObject::callStaticMethod<void>(AndroidBridgeClass, "clearToken",
        "(Landroid/app/Activity;Ljava/lang/String;)V",
        Activity.object<jobject>(), JniToken.object<jstring>());
}

void AppGoogleAccount::AndroidAuthorize(bool bSilent, const QString& AccountEmail)
{
    qCInfo(LogSync) << "Requesting Android authorization, silent =" << bSilent;

    QJniObject Activity = QNativeInterface::QAndroidApplication::context();
    QJniObject Scopes = QJniObject::fromString(AndroidScopes);
    QJniObject Email = QJniObject::fromString(AccountEmail);

    QJniObject::callStaticMethod<void>(AndroidBridgeClass, "authorize",
        "(Landroid/app/Activity;Ljava/lang/String;ZLjava/lang/String;)V",
        Activity.object<jobject>(), Scopes.object<jstring>(), jboolean(bSilent), Email.object<jstring>());
}

void AppGoogleAccount::HandleAndroidAuthorized(const QString& AccessToken)
{
    if (bSilentPending)
    {
        bSilentPending = false;

        const std::optional<AppAccount> Account{Registry->GetActiveAccount()};

        if (!Account.has_value() || Account->Id != AndroidTokenAccountId)
        {
            DeliverToken(MakeFailure(QStringLiteral("the account changed during the request")), QString());
        }
        else
        {
            AndroidToken = AccessToken;
            AndroidTokenExpiresAt = QDateTime::currentMSecsSinceEpoch() + AndroidTokenLifetimeMilliseconds;

            DeliverToken(std::nullopt, AndroidToken);
        }

        if (bInteractivePending)
        {
            AndroidAuthorize(false, LoginHint);
        }

        return;
    }

    if (!bInteractivePending)
    {
        return;
    }

    bInteractivePending = false;

    FinishSignIn(AccessToken, QString());
}

void AppGoogleAccount::HandleAndroidAuthorizationFailed(const QString& Message, bool bRefused)
{
    qCWarning(LogSync) << "Android authorization failed:" << Message << ", refused =" << bRefused;

    if (bSilentPending)
    {
        bSilentPending = false;

        DeliverToken(MakeFailure(Message, bRefused ? AppCloudFailureKind::Credential : AppCloudFailureKind::Transient),
                     QString());

        if (bInteractivePending)
        {
            AndroidAuthorize(false, LoginHint);
        }

        return;
    }

    if (!bInteractivePending)
    {
        return;
    }

    bInteractivePending = false;

    FailSignIn(tr("Couldn't sign in with Google. %1").arg(Message));
}

void AppGoogleAccount::DeliverToken(const std::optional<AppCloudFailure>& Failure, const QString& Token)
{
    for (const TokenCallback& Done : std::exchange(Waiting, {}))
    {
        Done(Failure, Token);
    }
}

bool AppGoogleAccount::LoadClient()
{
    return true;
}

#elif defined(IKONIKA_DESKTOP)

void AppGoogleAccount::SignIn(const QString& AccountEmail)
{
    if (!bConfigured)
    {
        SetLastError(tr("Set up the Google client file to turn on sync."));

        return;
    }

    LoginHint = AccountEmail;

    PrepareFlow();

    if (ReplyHandler == nullptr || !ReplyHandler->isListening())
    {
        SetLastError(tr("Couldn't receive Google's sign-in response on port %1.").arg(LoopbackPort));

        return;
    }

    ReplyHandler->setCallbackText(MakeBrowserCallbackPage());

    qCInfo(LogSync) << "The user asked to sign in, opening the browser, preselected account" << LoginHint;

    SetBusy(true);
    SetLastError(QString());
    SignInTimeout.start();

    Flow->grant();
}

QString AppGoogleAccount::MakeBrowserCallbackPage()
{
    QFile IconFile{QStringLiteral(":/icons/AppIcon.png")};
    QString Icon;
    if (IconFile.open(QIODevice::ReadOnly))
    {
        Icon = QStringLiteral(R"html(<img src="data:image/png;base64,%1" width="68" height="68" alt="">)html")
            .arg(QString::fromLatin1(IconFile.readAll().toBase64()));
    }

    return QStringLiteral(R"html(
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <style>
            :root {
                color-scheme: light dark;
                --page: #e4e1d7;
                --card: #f8f6ef;
                --text: #2e2a25;
                --subtle: #57534b;
                --border: #cbc6b8;
                --glow: #f5f2ea;
            }
            @media (prefers-color-scheme: dark) {
                :root {
                    --page: #262624;
                    --card: #30302e;
                    --text: #f2f0e9;
                    --subtle: #c2c0b6;
                    --border: #4a4744;
                    --glow: #363a42;
                }
            }
            body {
                box-sizing: border-box;
                min-height: 100vh;
                margin: 0;
                padding: 20px;
                display: grid;
                align-items: center;
                justify-items: center;
                background: radial-gradient(ellipse at 50% 0%, var(--glow), var(--page) 65%);
                color: var(--text);
                font: 1rem/1.5 system-ui, sans-serif;
            }
            main {
                box-sizing: border-box;
                width: min(100%, 440px);
                padding: clamp(24px, 6vw, 48px);
                border: 1px solid var(--border);
                border-radius: 24px;
                background: var(--card);
                box-shadow: 0 16px 40px rgb(0 0 0 / 9%);
                text-align: center;
                overflow-wrap: anywhere;
            }
            img { display: block; margin: 0 auto 24px; }
            h1 { margin: 0; font: 600 clamp(1.75rem, 4vw, 2.375rem)/1.12 Georgia, serif; }
            p { margin: 12px 0 0; color: var(--subtle); }
        </style>
        <main lang="%1">
            %2
            <h1>%3</h1>
            <p>%4</p>
        </main>
    )html").arg(QLocale{}.bcp47Name(), Icon, tr("Return to Ikonika").toHtmlEscaped(),
                tr("You can close this tab now.").toHtmlEscaped());
}

void AppGoogleAccount::PrepareFlow()
{
    if (Flow != nullptr)
    {
        return;
    }

    ReplyHandler = std::make_unique<QOAuthHttpServerReplyHandler>(LoopbackPort, this);

    Flow = std::make_unique<QOAuth2AuthorizationCodeFlow>(ClientId, AuthorizationEndpoint, TokenEndpoint,
                                                          Network.get(), this);

    Flow->setReplyHandler(ReplyHandler.get());
    Flow->setRequestedScopeTokens({"openid", "email", "profile", DriveScope.toUtf8()});
    Flow->setClientIdentifierSharedKey(ClientSecret);
    Flow->setModifyParametersFunction(
        [this](QAbstractOAuth::Stage Stage, QMultiMap<QString, QVariant>* Parameters)
        {
            if (Stage != QAbstractOAuth::Stage::RequestingAuthorization)
            {
                return;
            }

            if (LoginHint.isEmpty())
            {
                Parameters->insert(QStringLiteral("prompt"), QStringLiteral("select_account"));
                return;
            }

            Parameters->insert(QStringLiteral("login_hint"), LoginHint);
        });

    connect(Flow.get(), &QAbstractOAuth::granted, this, [this]
            {
                if (!Flow->grantedScopeTokens().contains(DriveScope.toUtf8()))
                {
                    qCWarning(LogSync) << "Google granted only" << Flow->grantedScopeTokens();

                    FailSignIn(tr("Sign in again and allow Ikonika to access Google Drive."));

                    return;
                }

                const QString RefreshToken{Flow->refreshToken()};

                if (RefreshToken.isEmpty())
                {
                    FailSignIn(tr("Google didn't let Ikonika keep you signed in. Try signing in again."));

                    return;
                }

                FinishSignIn(Flow->token(), RefreshToken);
            });

    connect(Flow.get(), &QAbstractOAuth2::serverReportedErrorOccurred, this,
            [this](const QString& Error, const QString& Description, const QUrl&)
            {
                LastServerError = Description.isEmpty() ? Error : Description;

                qCWarning(LogSync) << "Google refused the sign-in:" << Error << "-" << Description;
            });

    connect(Flow.get(), &QAbstractOAuth::requestFailed, this, [this](QAbstractOAuth::Error Error)
            {
                const QString Reason = LastServerError.isEmpty() ? QStringLiteral("error %1").arg(int(Error))
                                                                 : LastServerError;
                LastServerError.clear();

                FailSignIn(tr("Couldn't sign in with Google. %1").arg(Reason));
            });

    connect(Flow.get(), &QAbstractOAuth::authorizeWithBrowser, this, [](const QUrl& Url)
            {
                if (!QDesktopServices::openUrl(Url))
                {
                    qCWarning(LogSync) << "Could not open the system browser for sign-in";
                }
            });
}

bool AppGoogleAccount::LoadClient()
{
    for (const QString& Pattern : CredentialCandidates())
    {
        const QFileInfo PatternInfo(Pattern);
        const QDir Directory(PatternInfo.absolutePath());

        const QStringList Matches = Directory.entryList({PatternInfo.fileName()}, QDir::Files);

        if (Matches.isEmpty())
        {
            continue;
        }

        const QString Path = Directory.absoluteFilePath(Matches.first());
        QFile File(Path);

        if (!File.open(QIODevice::ReadOnly))
        {
            continue;
        }

        const QJsonObject Object = QJsonDocument::fromJson(File.readAll()).object();
        const QJsonObject Installed = Object.value(QStringLiteral("installed")).toObject();

        ClientId = Installed.value(QStringLiteral("client_id")).toString();
        ClientSecret = Installed.value(QStringLiteral("client_secret")).toString();

        if (ClientId.isEmpty())
        {
            ClientId = Object.value(QStringLiteral("client_id")).toString();
            ClientSecret = Object.value(QStringLiteral("client_secret")).toString();
        }

        if (ClientId.isEmpty())
        {
            continue;
        }

        qCInfo(LogSync) << "Google client loaded from" << Path;

        return true;
    }

    SetLastError(tr("Google sign-in needs the google-oauth.json file next to Ikonika."));

    return false;
}

#endif

#if !defined(Q_OS_ANDROID)

void AppGoogleAccount::ForgetToken()
{
    InvalidateToken();
}

void AppGoogleAccount::ClearToken(const QString& Token)
{
    Q_UNUSED(Token);
}

void AppGoogleAccount::RequestToken(TokenCallback Done)
{
    if (Tokens == nullptr)
    {
        Done(MakeFailure(QStringLiteral("sync is not configured")), QString());

        return;
    }

    Tokens->RequestToken(std::move(Done));
}

void AppGoogleAccount::InvalidateToken()
{
    if (Tokens != nullptr)
    {
        Tokens->InvalidateToken();
    }
}

#endif

#if defined(Q_OS_IOS)

void AppGoogleAccount::SignIn(const QString& AccountEmail)
{
    if (!bConfigured)
    {
        SetLastError(tr("This version of Ikonika doesn't support sync."));

        return;
    }

    const QString Scheme{MakeCallbackScheme(ClientId)};

    LoginHint = AccountEmail;
    PkceVerifier = MakeRandomText(64);
    PkceState = MakeRandomText(24);
    RedirectUri = Scheme + QStringLiteral(":/oauth2redirect");

    const QByteArray Challenge{QCryptographicHash::hash(PkceVerifier.toLatin1(), QCryptographicHash::Sha256)
                                   .toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals)};

    QUrlQuery Query;
    Query.addQueryItem(QStringLiteral("client_id"), ClientId);
    Query.addQueryItem(QStringLiteral("redirect_uri"), RedirectUri);
    Query.addQueryItem(QStringLiteral("response_type"), QStringLiteral("code"));
    Query.addQueryItem(QStringLiteral("scope"), QStringList{QStringLiteral("openid"), QStringLiteral("email"),
                                                            QStringLiteral("profile"), DriveScope}.join(QLatin1Char(' ')));
    Query.addQueryItem(QStringLiteral("code_challenge"), QString::fromLatin1(Challenge));
    Query.addQueryItem(QStringLiteral("code_challenge_method"), QStringLiteral("S256"));
    Query.addQueryItem(QStringLiteral("state"), PkceState);

    if (LoginHint.isEmpty())
    {
        Query.addQueryItem(QStringLiteral("prompt"), QStringLiteral("select_account"));
    }
    else
    {
        Query.addQueryItem(QStringLiteral("login_hint"), LoginHint);
    }

    QUrl Url{AuthorizationEndpoint};
    Url.setQuery(Query);

    qCInfo(LogSync) << "The user asked to sign in, preselected account" << LoginHint;

    SetBusy(true);
    SetLastError(QString());
    SignInTimeout.start();

    const bool bStarted = AppIosSignIn::Start(Url, Scheme, [this](const QUrl& Callback, const QString& Error,
                                                                 bool bCancelled)
    {
        if (!bBusy)
        {
            return;
        }

        if (bCancelled)
        {
            qCInfo(LogSync) << "The user closed the sign-in sheet";

            FailSignIn(QString());

            return;
        }

        const QUrlQuery Answer{Callback};

        if (!Error.isEmpty() || Answer.hasQueryItem(QStringLiteral("error")))
        {
            const QString Reason{Error.isEmpty() ? Answer.queryItemValue(QStringLiteral("error")) : Error};

            FailSignIn(tr("Couldn't sign in with Google. %1").arg(Reason));

            return;
        }

        if (Answer.queryItemValue(QStringLiteral("state")) != PkceState)
        {
            FailSignIn(tr("Couldn't verify the Google sign-in response. Try again."));

            return;
        }

        ExchangeCode(Answer.queryItemValue(QStringLiteral("code"), QUrl::FullyDecoded));
    });

    if (!bStarted)
    {
        FailSignIn(tr("Couldn't open Google's sign-in page."));
    }
}

void AppGoogleAccount::ExchangeCode(const QString& Code)
{
    QUrlQuery Form;
    Form.addQueryItem(QStringLiteral("grant_type"), QStringLiteral("authorization_code"));
    Form.addQueryItem(QStringLiteral("code"), Code);
    Form.addQueryItem(QStringLiteral("client_id"), ClientId);
    Form.addQueryItem(QStringLiteral("redirect_uri"), RedirectUri);
    Form.addQueryItem(QStringLiteral("code_verifier"), PkceVerifier);

    QNetworkRequest Request(TokenEndpoint);
    Request.setHeader(QNetworkRequest::ContentTypeHeader, QStringLiteral("application/x-www-form-urlencoded"));
    Request.setTransferTimeout(TokenTimeoutMilliseconds);

    qCInfo(LogSync) << "Exchanging the sign-in code for tokens";

    QNetworkReply* Reply = Network->post(Request, Form.toString(QUrl::FullyEncoded).toUtf8());

    connect(Reply, &QNetworkReply::finished, this, [this, Reply]
            {
                Reply->deleteLater();

                const QJsonObject Answer = QJsonDocument::fromJson(Reply->readAll()).object();

                if (Reply->error() != QNetworkReply::NoError)
                {
                    const QString Reason{Answer.value(QStringLiteral("error_description")).toString()};

                    FailSignIn(tr("Couldn't sign in with Google. %1").arg(Reason.isEmpty() ? Reply->errorString() : Reason));

                    return;
                }

                const QString RefreshToken{Answer.value(QStringLiteral("refresh_token")).toString()};

                if (RefreshToken.isEmpty())
                {
                    FailSignIn(tr("Google didn't let Ikonika keep you signed in. Try signing in again."));

                    return;
                }

                FinishSignIn(Answer.value(QStringLiteral("access_token")).toString(), RefreshToken);
            });
}

bool AppGoogleAccount::LoadClient()
{
    ClientId = AppIosSignIn::ReadClientId();

    if (ClientId.isEmpty())
    {
        qCInfo(LogSync) << "This build carries no Google client id, sync stays off";

        return false;
    }

    qCInfo(LogSync) << "Google client id read from the app bundle";

    return true;
}

#endif
