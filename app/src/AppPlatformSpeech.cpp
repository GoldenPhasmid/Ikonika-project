#include "AppPlatformSpeech.h"

#include "core/FTLog.h"
#include "core/FTSettings.h"

#include <QGuiApplication>
#include <QSettings>
#include <QThreadPool>
#include <QtCore/qcoreapplication_platform.h>
#include <QtCore/qjniarray.h>
#include <QtCore/qjnienvironment.h>
#include <QtCore/qjniobject.h>

#include <algorithm>
#include <iterator>

namespace
{
    constexpr const char* PlatformSpeechClass = "com/goldenphasmid/ikonika/PlatformSpeech";
    constexpr const char* ReadAloudSessionClass = "com/goldenphasmid/ikonika/ReadAloudSession";

    void PlatformInitialize()
    {
        QJniObject Activity = QNativeInterface::QAndroidApplication::context();

        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "initialize",
            "(Landroid/content/Context;)V", Activity.object<jobject>());
    }

    void PlatformSpeak(const FSpeechRequest& Request, const QString& VoiceId)
    {
        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "speak",
            Request.Text, Request.LanguageCode, Request.RateScale, VoiceId);
    }

    void PlatformStop()
    {
        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "stop", "()V");
    }

    void PlatformSetRate(float Rate)
    {
        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "setRate", "(F)V", Rate);
    }

    void PlatformNarrate(int Id, const QString& Text, const QString& Language, float RateScale, const QString& VoiceId,
                         int PauseMilliseconds)
    {
        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "narrate",
            static_cast<jint>(Id), Text, Language, RateScale, VoiceId, static_cast<jint>(PauseMilliseconds));
    }

    void PlatformStopNarration()
    {
        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "stopNarration", "()V");
    }

    bool PlatformPauseNarration()
    {
        return QJniObject::callStaticMethod<jboolean>(PlatformSpeechClass, "pauseNarration", "()Z") == JNI_TRUE;
    }

    bool PlatformResumeNarration()
    {
        return QJniObject::callStaticMethod<jboolean>(PlatformSpeechClass, "resumeNarration", "()Z") == JNI_TRUE;
    }

    bool PlatformOpenVoiceSettings()
    {
        QJniObject Context = QNativeInterface::QAndroidApplication::context();

        return QJniObject::callStaticMethod<jboolean>(PlatformSpeechClass, "openVoiceSettings",
            "(Landroid/content/Context;)Z", Context.object<jobject>()) == JNI_TRUE;
    }

    void PlatformRefreshVoices()
    {
        QJniObject::callStaticMethod<void>(PlatformSpeechClass, "refreshVoices", "()V");
    }

    void PlatformUpdateNarrationSession(const QString& Title, bool bStarted, bool bPlaying)
    {
        QJniObject Context = QNativeInterface::QAndroidApplication::context();
        QJniObject JniTitle = QJniObject::fromString(Title);

        QJniObject::callStaticMethod<void>(ReadAloudSessionClass, "update",
            "(Landroid/content/Context;Ljava/lang/String;ZZ)V",
            Context.object<jobject>(), JniTitle.object<jstring>(),
            static_cast<jboolean>(bStarted), static_cast<jboolean>(bPlaying));
    }

    void NativeOnPlayRequested(JNIEnv*, jclass)
    {
        AppSpeech::Get().ReportNarrationPlayRequested();
    }

    void NativeOnPauseRequested(JNIEnv*, jclass)
    {
        AppSpeech::Get().ReportNarrationPauseRequested();
    }

    void NativeOnStopRequested(JNIEnv*, jclass)
    {
        AppSpeech::Get().ReportNarrationStopRequested();
    }

    void NativeOnSpeakingChanged(JNIEnv*, jclass, jboolean Speaking)
    {
        AppSpeech::Get().ReportSpeaking(Speaking == JNI_TRUE);
    }

    void NativeOnVoicesChanged(JNIEnv*, jclass)
    {
        QMetaObject::invokeMethod(&AppSpeech::Get(), &AppSpeech::ready, Qt::QueuedConnection);
    }

    void NativeOnNarrationStarted(JNIEnv*, jclass, jint Id)
    {
        AppSpeech::Get().ReportNarrationStarted(static_cast<int>(Id));
    }

    void NativeOnNarrationFinished(JNIEnv*, jclass, jint Id)
    {
        AppSpeech::Get().ReportNarrationFinished(static_cast<int>(Id));
    }

    void NativeOnNarrationFailed(JNIEnv*, jclass)
    {
        AppSpeech::Get().ReportNarrationFailed();
    }

    void NativeOnDiagnostic(JNIEnv*, jclass, jstring Message)
    {
        qCInfo(LogSpeech) << "engine:" << QJniObject(Message).toString();
    }

    void RegisterSpeakingBridge()
    {
        static const JNINativeMethod Methods[] = {
            { "nativeOnDiagnostic", "(Ljava/lang/String;)V",
              reinterpret_cast<void*>(&NativeOnDiagnostic) },
            { "nativeOnSpeakingChanged", "(Z)V",
              reinterpret_cast<void*>(&NativeOnSpeakingChanged) },
            { "nativeOnVoicesChanged", "()V", reinterpret_cast<void*>(&NativeOnVoicesChanged) },
            { "nativeOnNarrationStarted", "(I)V",
              reinterpret_cast<void*>(&NativeOnNarrationStarted) },
            { "nativeOnNarrationFinished", "(I)V",
              reinterpret_cast<void*>(&NativeOnNarrationFinished) },
            { "nativeOnNarrationFailed", "()V",
              reinterpret_cast<void*>(&NativeOnNarrationFailed) },
        };

        QJniEnvironment Env;

        if (!Env.registerNativeMethods(PlatformSpeechClass, Methods, static_cast<int>(std::size(Methods))))
        {
            qCWarning(LogSpeech) << "Could not register the speaking state bridge";
        }

        static const JNINativeMethod SessionMethods[] = {
            { "nativeOnPlayRequested", "()V", reinterpret_cast<void*>(&NativeOnPlayRequested) },
            { "nativeOnPauseRequested", "()V", reinterpret_cast<void*>(&NativeOnPauseRequested) },
            { "nativeOnStopRequested", "()V", reinterpret_cast<void*>(&NativeOnStopRequested) },
        };

        if (!Env.registerNativeMethods(ReadAloudSessionClass, SessionMethods, static_cast<int>(std::size(SessionMethods))))
        {
            qCWarning(LogSpeech) << "Could not register the read aloud session bridge";
        }
    }
}

AppPlatformSpeech::AppPlatformSpeech()
{
    NarrationPool.setMaxThreadCount(1);

    RegisterSpeakingBridge();
    ApplyStoredSettings();

    // Every change to the engine's voice list arrives as ready, ahead of the listeners that re-read it.
    connect(this, &AppSpeech::ready, this, [this]()
    {
        VoiceCache.clear();
    });

    // Voices installed in the system settings appear once the user comes back.
    connect(qGuiApp, &QGuiApplication::applicationStateChanged, this, [](Qt::ApplicationState State)
    {
        if (State == Qt::ApplicationActive)
        {
            PlatformRefreshVoices();
        }
    });
}

void AppPlatformSpeech::ApplyStoredSettings()
{
    const QSettings Settings(FTSettings::Get().OpenStore());

    Speed = std::clamp(Settings.value(SpeedKey, 1.0).toFloat(), MinimumSpeechSpeed, MaximumSpeechSpeed);
    bEnabled = Settings.value(EnabledKey, true).toBool();

    PlatformSetRate(Speed);
}

void AppPlatformSpeech::ReloadFromSettings()
{
    ApplyStoredSettings();

    qCInfo(LogSpeech) << "Speech settings reloaded for the open workspace, enabled =" << bEnabled;
}

void AppPlatformSpeech::Prewarm()
{
    PlatformInitialize();
}

void AppPlatformSpeech::SpeakNow(const FSpeechRequest& Request)
{
    if (!bEnabled)
    {
        ReportSpeaking(false);

        return;
    }

    const QString VoiceId{GetPlatformVoiceId(Request.LanguageCode)};
    QThreadPool::globalInstance()->start([Request, VoiceId]()
    {
        PlatformSpeak(Request, VoiceId);
    });
}

void AppPlatformSpeech::StopSpeaking()
{
    QThreadPool::globalInstance()->start([]()
    {
        PlatformStop();
    });

    ReportSpeaking(false);
}

void AppPlatformSpeech::SetSpeed(float Value)
{
    FTSettings::Get().Write(SpeedKey, Value);

    Speed = std::clamp(Value, MinimumSpeechSpeed, MaximumSpeechSpeed);

    PlatformSetRate(Speed);
}

void AppPlatformSpeech::SetEnabled(bool bValue)
{
    QSettings Stored(FTSettings::Get().OpenStore());
    Stored.setValue(EnabledKey, bValue);

    bEnabled = bValue;

    if (!bEnabled)
    {
        PlatformStop();
    }

    emit enabledChanged(bValue);
}

bool AppPlatformSpeech::IsAvailable() const
{
    return true;
}

bool AppPlatformSpeech::IsEnabled() const
{
    return bEnabled;
}

float AppPlatformSpeech::GetSpeed() const
{
    return Speed;
}

QList<FTPlatformVoice> AppPlatformSpeech::GetPlatformVoices(const QString& LanguageCode) const
{
    const auto Cached = VoiceCache.constFind(LanguageCode);

    if (Cached != VoiceCache.constEnd())
    {
        return *Cached;
    }

    const auto Options = QJniObject::callStaticMethod<QJniArray<QString>>(
        PlatformSpeechClass, "getVoiceOptions", LanguageCode);
    const qsizetype Count{Options.size()};
    QList<FTPlatformVoice> Voices;
    Voices.reserve(Count / 2);

    for (qsizetype Index = 0; Index + 1 < Count; Index += 2)
    {
        Voices.append(FTPlatformVoice{Options.at(Index), Options.at(Index + 1)});
    }

    VoiceCache.insert(LanguageCode, Voices);

    return Voices;
}

bool AppPlatformSpeech::OpenVoiceSettings()
{
    if (!PlatformOpenVoiceSettings())
    {
        qCWarning(LogSpeech) << "No system screen could be opened to install voices";

        return false;
    }

    return true;
}

bool AppPlatformSpeech::CanNarrate() const
{
    return bEnabled;
}

void AppPlatformSpeech::QueueNarration(int Id, const QString& Text, const QString& LanguageCode)
{
    const float RateScale{GetSentenceSpeed()};
    const QString VoiceId{GetPlatformVoiceId(LanguageCode)};
    const int PauseMilliseconds{qRound(GetNarrationPause() * 1000.0f)};

    NarrationPool.start([Id, Text, LanguageCode, RateScale, VoiceId, PauseMilliseconds]()
    {
        PlatformNarrate(Id, Text, LanguageCode, RateScale, VoiceId, PauseMilliseconds);
    });
}

void AppPlatformSpeech::StopNarration()
{
    NarrationPool.start([]() { PlatformStopNarration(); });
}

bool AppPlatformSpeech::PauseNarration()
{
    NarrationPool.waitForDone();

    return PlatformPauseNarration();
}

bool AppPlatformSpeech::ResumeNarration()
{
    NarrationPool.waitForDone();

    return PlatformResumeNarration();
}

void AppPlatformSpeech::UpdateNarrationSession(const QString& Title, bool bStarted, bool bPlaying)
{
    NarrationPool.start([Title, bStarted, bPlaying]() { PlatformUpdateNarrationSession(Title, bStarted, bPlaying); });
}
