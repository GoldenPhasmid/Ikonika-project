#include "SettingsStore.h"

#include "AppCatalog.h"
#include "AppDatabase.h"
#include "AppDictionary.h"
#include "AppPackageDownloader.h"
#include "AppScheduleOptimizer.h"
#include "AppSpeech.h"
#include "AppWebSearch.h"
#include "controllers/AppSyncController.h"

#include "core/FTLog.h"
#include "core/FTSchedule.h"
#include "core/FTSchema.h"
#include "core/FTCardStore.h"
#include "core/FTSettings.h"
#include "core/FTWordForms.h"

#include <QDate>
#include <QMutexLocker>
#include <QVariantMap>

#include <algorithm>
#include <functional>
#include <map>
#include <memory>
#include <set>

#include "AppLocalization.h"

namespace
{
    /** A line for the voice sample button, chosen so the differences between voices are audible in
        one sentence rather than needing several words to emerge. A language without a line plays
        nothing, since another language's sentence read in its voice is worse than silence. */
    QString VoiceSampleLine(const std::string& TargetLanguage)
    {
        if (TargetLanguage == "en")
        {
            return SettingsStore::tr("The little dog eats a red apple and drinks cold water from the old well.");
        }

        if (TargetLanguage == "es")
        {
            // Rolled r, the ñ, and a diphthong.
            return SettingsStore::tr("El perro pequeño come una manzana roja y bebe agua fría.");
        }

        if (TargetLanguage == "pt")
        {
            // Nasal vowels, a reduced final vowel and the lh sound.
            return SettingsStore::tr("O cão pequeno come uma maçã vermelha e bebe água fria do velho poço.");
        }

        if (TargetLanguage == "fr")
        {
            // Nasal vowels, a liaison and two accents.
            return SettingsStore::tr("Le chien mange une pomme rouge et boit de l'eau fraîche.");
        }

        if (TargetLanguage == "it")
        {
            return SettingsStore::tr("Il cagnolino mangia una mela rossa e beve acqua fredda dal vecchio pozzo.");
        }

        if (TargetLanguage == "de")
        {
            return QStringLiteral("Der kleine Hund frisst einen roten Apfel und trinkt frisches Wasser.");
        }

        if (TargetLanguage == "uk")
        {
            return QStringLiteral("Маленький пес їсть червоне яблуко і п'є свіжу воду.");
        }

        return {};
    }
}

SettingsStore::SettingsStore(QObject* Parent)
    : QObject(Parent)
{
    // Long enough that stepping through voices or dragging the slider renders once, short enough
    // that a single deliberate change still sounds immediate.
    SampleDelay.setInterval(350);
    SampleDelay.setSingleShot(true);

    connect(&SampleDelay, &QTimer::timeout, this, &SettingsStore::PlaySampleNow);

    // Voices load on a worker after startup; audioAvailable, voiceNames and speakerCount read as
    // "no voice yet" until this fires, then as whatever actually loaded.
    connect(&AppSpeech::Get(), &AppSpeech::ready, this,
            &SettingsStore::audioSettingsChanged);
    connect(&AppSpeech::Get(), &AppSpeech::sentenceSpeedChanged, this,
            &SettingsStore::audioSettingsChanged);
    connect(&AppSpeech::Get(), &AppSpeech::sentencePauseChanged, this,
            &SettingsStore::audioSettingsChanged);
    connect(&AppSpeech::Get(), &AppSpeech::platformVoiceChanged, this,
            &SettingsStore::audioSettingsChanged);
    connect(&AppCatalog::Get(), &AppCatalog::catalogChanged, this,
            &SettingsStore::audioSettingsChanged);
    connect(&AppCatalog::Get(), &AppCatalog::catalogChanged, this,
            &SettingsStore::webSearchChanged);
    connect(&AppDictionary::Notifier(), &AppDictionaryNotifier::languagesChanged, this,
            &SettingsStore::languagesChanged);
    connect(this, &SettingsStore::languagesChanged, this, &SettingsStore::languageNamesChanged);
    connect(this, &SettingsStore::languagesChanged, this, &SettingsStore::audioSettingsChanged);
    connect(this, &SettingsStore::languagesChanged, this, &SettingsStore::webSearchChanged);
    connect(&AppLocalization::Get(), &AppLocalization::languageChanged, this,
            &SettingsStore::languageNamesChanged);

    if (AppSyncController* Sync{AppSyncController::GetInstance()})
    {
        connect(Sync, &AppSyncController::dataMerged, this, &SettingsStore::OnSettingsApplied);
    }

    if (AppScheduleOptimizer* Optimizer{AppScheduleOptimizer::GetInstance()})
    {
        connect(Optimizer, &AppScheduleOptimizer::weightsChanged, this, &SettingsStore::scheduleSettingsChanged);
    }

    if (!AppDatabase::Get().Initialise())
    {
        SetLastError(AppDatabase::Get().GetLastError());

        return;
    }

}

bool SettingsStore::IsReady() const
{
    return AppDatabase::Get().IsReady() && AppDictionary::GetActive().IsReady();
}

QString SettingsStore::GetLastError() const
{
    return LastError;
}

void SettingsStore::clearLastError()
{
    SetLastError(QString());
}

QString SettingsStore::GetDatabasePath() const
{
    return AppDatabase::Get().GetFilePath();
}

bool SettingsStore::IsAudioAvailable() const
{
    const QMutexLocker Guard(&AppSpeech::Get().Lock());

    return AppSpeech::Get().IsAvailable();
}

bool SettingsStore::IsAudioEnabled() const
{
    const QMutexLocker Guard(&AppSpeech::Get().Lock());

    return AppSpeech::Get().IsEnabled();
}

void SettingsStore::SetAudioEnabled(bool bValue)
{
    {
        const QMutexLocker Guard(&AppSpeech::Get().Lock());

        if (AppSpeech::Get().IsEnabled() == bValue)
        {
            return;
        }
    }

    AppSpeech::Get().SetEnabled(bValue);

    qCInfo(LogApp) << "Setting changed: audio enabled ->" << bValue;

    emit audioSettingsChanged();
}

void SettingsStore::OnSettingsApplied()
{
    const FTLanguageRules& Rules = FTSettings::Get().GetLanguageRules();

    if (!AppDictionary::Get().IsOpenFor(Rules.TargetLanguage, Rules.NativeLanguage))
    {
        qCInfo(LogApp) << "The merge changed the language pair to" << QString::fromStdString(Rules.TargetLanguage)
                       << "->" << QString::fromStdString(Rules.NativeLanguage) << ", dictionary opened"
                       << AppDictionary::Get().OpenSettingsPair();

        AppDatabase::Get().ApplyActiveLanguages();

        emit languagesChanged();
        emit audioSettingsChanged();
    }

    AppSpeech::Get().ReloadFromSettings();

    emit audioSettingsChanged();
    emit scheduleSettingsChanged();
    emit learningSettingsChanged();
    emit questionSideChanged();
    emit showArticleChanged();
    emit webSearchChanged();

    SessionSettings::NotifyDisplayChanged();
}

QVariantList SettingsStore::GetPlatformSpeechVoices() const
{
    return ListPlatformVoices(GetTargetLanguageCode());
}

void SettingsStore::selectPlatformSpeechVoice(const QString& LanguageCode, const QString& Id)
{
    if (LanguageCode != GetTargetLanguageCode() || !StorePlatformVoice(LanguageCode, Id))
    {
        return;
    }

    playVoiceSampleNow();
}

void SettingsStore::openVoiceSettings()
{
    qCInfo(LogApp) << "Opening the system voice settings";

    AppSpeech::Get().OpenVoiceSettings();
}

QVariantList SettingsStore::ListPlatformVoices(const QString& LanguageCode)
{
    const AppSpeech& Speech{AppSpeech::Get()};
    const QList<FTPlatformVoice> Voices{Speech.GetPlatformVoices(LanguageCode)};

    if (Voices.isEmpty())
    {
        return {};
    }

    const QString SelectedId{Speech.GetPlatformVoiceId(LanguageCode)};
    QVariantList Options;
    bool bHasSelection{false};

    for (const FTPlatformVoice& Voice : Voices)
    {
        const bool bSelected{Voice.Id == SelectedId};
        bHasSelection |= bSelected;
        Options.append(QVariantMap{{QStringLiteral("id"), Voice.Id},
                                   {QStringLiteral("name"), Voice.Name},
                                   {QStringLiteral("selected"), bSelected}});
    }

    Options.prepend(QVariantMap{{QStringLiteral("id"), QString()},
                                {QStringLiteral("name"), tr("Default")},
                                {QStringLiteral("selected"), !bHasSelection}});

    return Options;
}

bool SettingsStore::StorePlatformVoice(const QString& LanguageCode, const QString& Id)
{
    AppSpeech& Speech{AppSpeech::Get()};
    const QList<FTPlatformVoice> Voices{Speech.GetPlatformVoices(LanguageCode)};

    if (!Id.isEmpty() && std::ranges::find(Voices, Id, &FTPlatformVoice::Id) == Voices.end())
    {
        qCWarning(LogApp) << "No platform voice" << Id << "for" << LanguageCode;

        return false;
    }

    Speech.SetPlatformVoiceId(LanguageCode, Id);
    qCInfo(LogApp) << "Setting changed: platform voice for" << LanguageCode << "->" << Id;

    return true;
}

QString SettingsStore::GetVoiceSampleLine(const std::string& LanguageCode)
{
    return VoiceSampleLine(LanguageCode);
}

int SettingsStore::GetSpeakerCount() const
{
    const QMutexLocker Guard(&AppSpeech::Get().Lock());

    return AppSpeech::Get().GetVoiceInfo(AppSpeech::Get().GetActiveVoice()).SpeakerCount;
}

QVariantList SettingsStore::GetSpeechModels() const
{
    QVariantList Result;

    for (const FSpeechModel& Model : ListSpeechModels())
    {
        QVariantMap Entry;
        Entry[QStringLiteral("name")] = Model.Name;
        Entry[QStringLiteral("packageId")] = Model.PackageId;
        Entry[QStringLiteral("installed")] = Model.bInstalled;
        Entry[QStringLiteral("bytes")] = Model.Bytes;

        Result.append(Entry);
    }

    return Result;
}

int SettingsStore::GetSpeechModelIndex() const
{
    const std::vector<FSpeechModel> Models{ListSpeechModels()};
    const QString Preferred{AppSpeech::Get().GetPreferredVoiceName(GetTargetLanguageCode())};

    for (int Index = 0; Index < static_cast<int>(Models.size()); ++Index)
    {
        if (Models[static_cast<size_t>(Index)].VoiceName == Preferred)
        {
            return Index;
        }
    }

    return 0;
}

void SettingsStore::SetSpeechModelIndex(int Value)
{
    const std::vector<FSpeechModel> Models{ListSpeechModels()};

    if (Value < 0 || Value >= static_cast<int>(Models.size()) || Value == GetSpeechModelIndex())
    {
        return;
    }

    const FSpeechModel& Model{Models[static_cast<size_t>(Value)]};
    const QString Target{GetTargetLanguageCode()};

    AppSpeech::Get().SetPreferredVoiceName(Target, Model.VoiceName);

    qCInfo(LogApp) << "Setting changed: text to speech model for" << Target << "->" << Model.Name;

    if (!Model.bInstalled && !Model.PackageId.isEmpty())
    {
        qCInfo(LogApp) << "Downloading text to speech model" << Model.PackageId;

        AppPackageDownloader::Get().download(Model.PackageId);
    }

    emit audioSettingsChanged();
}

bool SettingsStore::IsDefaultSpeechModelActive() const
{
    return GetSpeechModelIndex() == 0;
}

std::vector<SettingsStore::FSpeechModel> SettingsStore::ListSpeechModels() const
{
    std::vector<FSpeechModel> Models{{tr("Supertonic"), QString(), QString(), true, 0}};

#if defined(IKONIKA_DESKTOP)
    const QString Target{GetTargetLanguageCode()};
    const std::string TargetCode{Target.toStdString()};

    std::vector<FTVoiceInfo> Loaded;

    {
        const QMutexLocker Guard(&AppSpeech::Get().Lock());

        for (int Index = 0; Index < AppSpeech::Get().GetVoiceCount(); ++Index)
        {
            FTVoiceInfo Info{AppSpeech::Get().GetVoiceInfo(Index)};

            if (Info.Engine != SupertonicEngine && IsLanguageSupported(Info, TargetCode))
            {
                Loaded.push_back(std::move(Info));
            }
        }
    }

    auto IsLoaded = [&Loaded](const QString& VoiceName)
    {
        return std::any_of(Loaded.begin(), Loaded.end(),
                           [&VoiceName](const FTVoiceInfo& Info) { return QString::fromStdString(Info.Name) == VoiceName; });
    };

    for (const QVariant& Item : AppCatalog::Get().GetPackages())
    {
        const QVariantMap Package{Item.toMap()};
        const QString VoiceName{Package.value(QStringLiteral("unpackTo")).toString()};

        if (Package.value(QStringLiteral("kind")).toString() != QLatin1String(CatalogKindVoice)
            || Package.value(QStringLiteral("target")).toString() != Target
            || !Package.value(QStringLiteral("compatible")).toBool()
            || VoiceName.isEmpty())
        {
            continue;
        }

        const QString Id{Package.value(QStringLiteral("id")).toString()};
        const QString Name{Package.value(QStringLiteral("name")).toString()};

        Models.push_back({Name.isEmpty() ? AppCatalog::Get().describePackage(Id) : Name, VoiceName, Id,
                          IsLoaded(VoiceName), Package.value(QStringLiteral("bytes")).toLongLong()});
    }

    for (const FTVoiceInfo& Info : Loaded)
    {
        const QString VoiceName{QString::fromStdString(Info.Name)};

        if (std::any_of(Models.begin(), Models.end(), [&VoiceName](const FSpeechModel& Model) { return Model.VoiceName == VoiceName; }))
        {
            continue;
        }

        Models.push_back({QString::fromStdString(Info.Engine + " " + Info.Speaker).trimmed(), VoiceName, QString(), true, 0});
    }
#endif

    return Models;
}

int SettingsStore::GetSpeakerId() const
{
    const QMutexLocker Guard(&AppSpeech::Get().Lock());

    return AppSpeech::Get().GetSpeakerId();
}

void SettingsStore::SetSpeakerId(int Value)
{
    {
        const QMutexLocker Guard(&AppSpeech::Get().Lock());

        if (AppSpeech::Get().GetSpeakerId() == Value)
        {
            return;
        }
    }

    AppSpeech::Get().SetSpeakerId(Value);

    qCInfo(LogApp) << "Setting changed: speaker ->" << Value;

    emit audioSettingsChanged();
}

qreal SettingsStore::GetSpeechSpeed() const
{
    const QMutexLocker Guard(&AppSpeech::Get().Lock());

    return AppSpeech::Get().GetSpeed();
}

void SettingsStore::SetSpeechSpeed(qreal Value)
{
    {
        const QMutexLocker Guard(&AppSpeech::Get().Lock());

        if (qFuzzyCompare(AppSpeech::Get().GetSpeed(), static_cast<float>(Value)))
        {
            return;
        }
    }

    AppSpeech::Get().SetSpeed(static_cast<float>(Value));

    qCInfo(LogApp) << "Setting changed: speech speed ->" << Value;

    emit audioSettingsChanged();
}

qreal SettingsStore::GetSentenceSpeechSpeed() const
{
    return AppSpeech::Get().GetSentenceSpeed();
}

void SettingsStore::SetSentenceSpeechSpeed(qreal Value)
{
    if (qFuzzyCompare(AppSpeech::Get().GetSentenceSpeed(), static_cast<float>(Value)))
    {
        return;
    }

    AppSpeech::Get().SetSentenceSpeed(static_cast<float>(Value));

    qCInfo(LogApp) << "Setting changed: sentence speech speed ->" << Value;

    emit audioSettingsChanged();
}

qreal SettingsStore::GetSentencePause() const
{
    return AppSpeech::Get().GetSentencePause();
}

void SettingsStore::SetSentencePause(qreal Value)
{
    if (qFuzzyCompare(AppSpeech::Get().GetSentencePause() + 1.0f, static_cast<float>(Value) + 1.0f))
    {
        return;
    }

    qCInfo(LogApp) << "Setting changed: pause between sentences ->" << Value << "s";

    AppSpeech::Get().SetSentencePause(static_cast<float>(Value));
}

qreal SettingsStore::GetMaximumSentencePause() const
{
    return AppSpeech::MaximumSentencePause;
}

qreal SettingsStore::GetMinimumSpeechSpeed() const
{
    return MinimumSpeechSpeed;
}

qreal SettingsStore::GetMaximumSpeechSpeed() const
{
    return MaximumSpeechSpeed;
}

int SettingsStore::GetCachedLineCount() const
{
    // From the settings rather than the service: the service is loaded on a worker and reports
    // nothing useful until it is, while the setting is what the user actually chose.
    return FTSettings::Get().GetSpeechRules().CachedLineCount;
}

void SettingsStore::SetCachedLineCount(int Value)
{
    if (GetCachedLineCount() == Value)
    {
        return;
    }

    AppSpeech::Get().SetCachedLineCount(Value);

    qCInfo(LogApp) << "Setting changed: cached voice lines ->" << GetCachedLineCount();

    emit audioSettingsChanged();
}

int SettingsStore::GetMinimumCachedLineCount() const
{
    return MinimumCachedLineCount;
}

int SettingsStore::GetMaximumCachedLineCount() const
{
    return MaximumCachedLineCount;
}

void SettingsStore::SetLastError(const QString& Message)
{
    if (LastError == Message)
    {
        return;
    }

    LastError = Message;

    emit lastErrorChanged();
}

bool SettingsStore::nukeDatabase()
{
    if (!IsReady())
    {
        return false;
    }

    if (!AppDatabase::Get().GetCardRepository().DeleteEverything())
    {
        SetLastError(tr("Couldn't delete your learning data."));

        qCWarning(LogApp) << "Failed to clear the database";

        return false;
    }

    qCWarning(LogApp) << "Database cleared: every word removed";

    SetLastError(QString());

    return true;
}

int SettingsStore::GetStageCount() const
{
    return GetLastStage();
}

int SettingsStore::GetLearningIntensity() const
{
    return static_cast<int>(FTSettings::Get().GetScheduleRules().IntensityIndex);
}

void SettingsStore::SetLearningIntensity(int Value)
{
    if (GetLearningIntensity() == Value || Value < 0 || Value > static_cast<int>(CustomIntensityIndex))
    {
        return;
    }

    FTSettings::Get().SetLearningIntensity(static_cast<size_t>(Value));

    const FTLearningIntensity& Intensity = FTSettings::Get().GetScheduleRules().GetIntensity();
    qCInfo(LogApp) << "Setting changed: learning intensity ->" << GetLearningIntensity() << "with recall target"
                   << Intensity.TargetRetention << "learned stability" << Intensity.LearnedStability
                   << "quick review stability" << Intensity.QuickReviewStability;

    emit scheduleSettingsChanged();
}

int SettingsStore::GetCustomTargetRetention() const
{
    return FTSettings::Get().GetScheduleRules().Custom.TargetRetention;
}

void SettingsStore::SetCustomTargetRetention(int Value)
{
    FTLearningIntensity Custom = FTSettings::Get().GetScheduleRules().Custom;
    Custom.TargetRetention = Value;
    SetCustomIntensity(Custom, "recall target", Value);
}

int SettingsStore::GetCustomLearnedStability() const
{
    return FTSettings::Get().GetScheduleRules().Custom.LearnedStability;
}

void SettingsStore::SetCustomLearnedStability(int Value)
{
    FTLearningIntensity Custom = FTSettings::Get().GetScheduleRules().Custom;
    Custom.LearnedStability = Value;
    SetCustomIntensity(Custom, "learned stability", Value);
}

int SettingsStore::GetCustomQuickReviewStability() const
{
    return FTSettings::Get().GetScheduleRules().Custom.QuickReviewStability;
}

void SettingsStore::SetCustomQuickReviewStability(int Value)
{
    FTLearningIntensity Custom = FTSettings::Get().GetScheduleRules().Custom;
    Custom.QuickReviewStability = Value;
    SetCustomIntensity(Custom, "quick review stability", Value);
}

void SettingsStore::SetCustomIntensity(const FTLearningIntensity& Custom, const char* Name, int Value)
{
    const FTLearningIntensity& Current = FTSettings::Get().GetScheduleRules().Custom;

    if (Current.TargetRetention == Custom.TargetRetention && Current.LearnedStability == Custom.LearnedStability
        && Current.QuickReviewStability == Custom.QuickReviewStability)
    {
        return;
    }

    FTSettings::Get().SetCustomIntensity(Custom);

    qCInfo(LogApp) << "Setting changed: custom" << Name << "->" << Value;

    emit scheduleSettingsChanged();
}

int SettingsStore::GetMinimumTargetRetention() const
{
    return MinimumTargetRetention;
}

int SettingsStore::GetMaximumTargetRetention() const
{
    return MaximumTargetRetention;
}

int SettingsStore::GetMinimumLearnedStability() const
{
    return MinimumLearnedStability;
}

int SettingsStore::GetMaximumLearnedStability() const
{
    return MaximumLearnedStability;
}

int SettingsStore::GetMaximumQuickReviewStability() const
{
    return MaximumQuickReviewStability;
}

QVariantList SettingsStore::GetSchedulePreview() const
{
    QVariantList Result;

    const int RememberedCount = static_cast<int>(PreviewSchedule(-1).ReviewDays.size());
    const int ForgottenAt = std::min(SchedulePreviewForgottenReview, std::max(RememberedCount - 1, 0));

    for (const int ForgottenReview : {-1, ForgottenAt})
    {
        const FTSchedulePreview Preview = PreviewSchedule(ForgottenReview);

        QVariantList Reviews;

        for (size_t Index = 0; Index < Preview.ReviewDays.size(); ++Index)
        {
            Reviews.append(QVariantMap{{QStringLiteral("day"), Preview.ReviewDays[Index]},
                                       {QStringLiteral("forgotten"), static_cast<int>(Index) == ForgottenReview},
                                       {QStringLiteral("quick"), static_cast<bool>(Preview.QuickReviews[Index])}});
        }

        Result.append(QVariantMap{{QStringLiteral("reviews"), Reviews},
                                  {QStringLiteral("completedDay"), Preview.CompletedDay}});
    }

    return Result;
}

int SettingsStore::GetDailyGoal() const
{
    return FTSettings::Get().GetIntensiveLearningRules().GetDailyGoal();
}

int SettingsStore::GetSessionsPerDay() const
{
    return FTSettings::Get().GetIntensiveLearningRules().SessionsPerDay;
}

void SettingsStore::SetSessionsPerDay(int Value)
{
    if (GetSessionsPerDay() == Value)
    {
        return;
    }

    FTSettings::Get().SetSessionsPerDay(Value);

    qCInfo(LogApp) << "Setting changed: sessions per day ->" << GetSessionsPerDay();

    emit learningSettingsChanged();
}

bool SettingsStore::IsArticleSpoken() const
{
    return FTSettings::Get().GetSpeechRules().bSpeakArticle;
}

void SettingsStore::SetSpeakArticle(bool bValue)
{
    if (IsArticleSpoken() == bValue)
    {
        return;
    }

    FTSettings::Get().SetSpeakArticle(bValue);

    qCInfo(LogApp) << "Setting changed: speak the article ->" << bValue;

    emit audioSettingsChanged();
}

bool SettingsStore::IsAutoSpeak() const
{
    return FTSettings::Get().GetSpeechRules().bAutoSpeak;
}

void SettingsStore::SetAutoSpeak(bool bValue)
{
    if (IsAutoSpeak() == bValue)
    {
        return;
    }

    AppSpeech::Get().SetAutoSpeak(bValue);

    qCInfo(LogApp) << "Setting changed: auto speak ->" << bValue;

    emit audioSettingsChanged();
}

int SettingsStore::GetQuestionSide() const
{
    return FTSettings::Get().GetExerciseDisplayRules().QuestionSide;
}

bool SettingsStore::IsArticleShown() const
{
    return FTSettings::Get().GetExerciseDisplayRules().bShowArticle;
}

void SettingsStore::SetShowArticle(bool bValue)
{
    if (IsArticleShown() == bValue)
    {
        return;
    }

    FTSettings::Get().SetShowArticle(bValue);

    qCInfo(LogApp) << "Setting changed: show the article ->" << bValue;

    SessionSettings::NotifyDisplayChanged();

    emit showArticleChanged();
}

bool SettingsStore::IsMissingArticleAllowed() const
{
    return FTSettings::Get().GetLeniencyRules().bAllowMissingArticle;
}

void SettingsStore::SetAllowMissingArticle(bool bValue)
{
    if (IsMissingArticleAllowed() == bValue)
    {
        return;
    }

    FTSettings::Get().SetAllowMissingArticle(bValue);

    qCInfo(LogApp) << "Setting changed: allow missing article ->" << bValue;

    emit learningSettingsChanged();
}

QString SettingsStore::GetOptionalPronoun() const
{
    return QString::fromStdString(GetOptionalFormsPronoun(FTSettings::Get().GetLanguageRules().TargetLanguage));
}

bool SettingsStore::IsOptionalPronounLearned() const
{
    return FTSettings::Get().IsOptionalPronounLearned();
}

void SettingsStore::SetLearnOptionalPronoun(bool bValue)
{
    if (IsOptionalPronounLearned() == bValue)
    {
        return;
    }

    FTSettings::Get().SetOptionalPronoun(bValue);

    qCInfo(LogApp) << "Setting changed: learn the optional pronoun ->" << bValue;

    emit learningSettingsChanged();
}

int SettingsStore::GetMaximumSessionsPerDay() const
{
    return MaximumSessionsPerDay;
}

SessionSettings* SettingsStore::GetTrainingSettings() const
{
    return &SessionSettings::Training();
}

SessionSettings* SettingsStore::GetReviewSettings() const
{
    return &SessionSettings::Review();
}

void SettingsStore::SetQuestionSide(int Value)
{
    if (Value < 0 || Value >= QuestionSideCount)
    {
        return;
    }

    if (GetQuestionSide() == Value)
    {
        return;
    }

    FTSettings::Get().SetQuestionSide(Value);

    qCInfo(LogApp) << "Setting changed: question side ->" << GetQuestionSide();

    emit questionSideChanged();
}

QStringList SettingsStore::GetQuestionSideNames() const
{
    // The word being learned is named by what it is rather than by its language, since the pair
    // being learned can change and these would then read backwards.
    return {tr("Word"), tr("Random"), tr("Translation")};
}

int SettingsStore::cycleQuestionSide()
{
    SetQuestionSide((GetQuestionSide() + 1) % QuestionSideCount);

    return GetQuestionSide();
}

int SettingsStore::GetCardsPerExercise() const
{
    return FTSettings::Get().GetIntensiveLearningRules().CardsPerExercise;
}

void SettingsStore::SetCardsPerExercise(int Value)
{
    if (GetCardsPerExercise() == Value)
    {
        return;
    }

    FTSettings::Get().SetCardsPerExercise(Value);

    qCInfo(LogApp) << "Setting changed: cards per exercise ->" << GetCardsPerExercise();

    emit learningSettingsChanged();
}

int SettingsStore::GetTrainingWordCount() const
{
    return FTSettings::Get().GetIntensiveLearningRules().TrainingWordCount;
}

void SettingsStore::SetTrainingWordCount(int Value)
{
    if (GetTrainingWordCount() == Value)
    {
        return;
    }

    FTSettings::Get().SetTrainingWordCount(Value);

    qCInfo(LogApp) << "Setting changed: training word count ->" << GetTrainingWordCount();

    emit learningSettingsChanged();
}

int SettingsStore::GetReviewWordCount() const
{
    return FTSettings::Get().GetRepetitionRules().ReviewWordCount;
}

void SettingsStore::SetReviewWordCount(int Value)
{
    if (GetReviewWordCount() == Value)
    {
        return;
    }

    FTSettings::Get().SetReviewWordCount(Value);

    qCInfo(LogApp) << "Setting changed: review word count ->" << GetReviewWordCount();

    emit learningSettingsChanged();
}

namespace
{
    /** The distinct languages that can be learned, in the order the dictionaries were scanned. */
    std::vector<std::string> AvailableTargetLanguages()
    {
        std::vector<std::string> Result;

        for (const FTLanguageRules& Pair : FTSettings::GetAvailableLanguagePairs())
        {
            if (std::find(Result.begin(), Result.end(), Pair.TargetLanguage) == Result.end())
            {
                Result.push_back(Pair.TargetLanguage);
            }
        }

        return Result;
    }

    /** Which languages one target can be translated into, which is whatever its dictionary was
        built with. */
    std::vector<std::string> AvailableNativeLanguages(const std::string& TargetLanguage)
    {
        std::vector<std::string> Result;

        for (const FTLanguageRules& Pair : FTSettings::GetAvailableLanguagePairs())
        {
            if (Pair.TargetLanguage != TargetLanguage)
            {
                continue;
            }

            if (std::find(Result.begin(), Result.end(), Pair.NativeLanguage) == Result.end())
            {
                Result.push_back(Pair.NativeLanguage);
            }
        }

        return Result;
    }

    QStringList ToNameList(const std::vector<std::string>& Codes)
    {
        QStringList Result;

        for (const std::string& Code : Codes)
        {
            Result.append(LanguageDisplayName(Code));
        }

        return Result;
    }

    int IndexOfCode(const std::vector<std::string>& Codes, const std::string& Wanted)
    {
        const auto Found = std::find(Codes.begin(), Codes.end(), Wanted);

        if (Found == Codes.end())
        {
            return 0;
        }

        return static_cast<int>(std::distance(Codes.begin(), Found));
    }
}

QStringList SettingsStore::GetTargetLanguageNames() const
{
    return ToNameList(AvailableTargetLanguages());
}

int SettingsStore::GetTargetLanguageIndex() const
{
    return IndexOfCode(AvailableTargetLanguages(),
                       FTSettings::Get().GetLanguageRules().TargetLanguage);
}

void SettingsStore::SetTargetLanguageIndex(int Index)
{
    const std::vector<std::string> Targets = AvailableTargetLanguages();

    if (Index < 0 || Index >= static_cast<int>(Targets.size()))
    {
        return;
    }

    // The native language is carried over where the new target offers it. SetLanguagePair falls back
    // to one the new target does have, so switching to a dictionary built without the current native
    // language moves rather than refusing.
    ApplyLanguagePair(Targets[static_cast<size_t>(Index)],
                      FTSettings::Get().GetLanguageRules().NativeLanguage);
}

void SettingsStore::selectTargetLanguage(const QString& Code)
{
    ApplyLanguagePair(Code.toStdString(), FTSettings::Get().GetLanguageRules().NativeLanguage);
}

void SettingsStore::selectLanguagePair(const QString& TargetCode, const QString& NativeCode)
{
    const std::string Native = NativeCode.isEmpty()
        ? FTSettings::Get().GetLanguageRules().NativeLanguage
        : NativeCode.toStdString();

    ApplyLanguagePair(TargetCode.toStdString(), Native);
}

QStringList SettingsStore::GetNativeLanguageNames() const
{
    return ToNameList(
        AvailableNativeLanguages(FTSettings::Get().GetLanguageRules().TargetLanguage));
}

QStringList SettingsStore::GetNativeLanguageCodes() const
{
    QStringList Result;

    for (const std::string& Code : AvailableNativeLanguages(FTSettings::Get().GetLanguageRules().TargetLanguage))
    {
        Result.append(QString::fromStdString(Code));
    }

    return Result;
}

int SettingsStore::GetNativeLanguageIndex() const
{
    const FTLanguageRules& Active = FTSettings::Get().GetLanguageRules();

    return IndexOfCode(AvailableNativeLanguages(Active.TargetLanguage), Active.NativeLanguage);
}

void SettingsStore::SetNativeLanguageIndex(int Index)
{
    const FTLanguageRules& Active = FTSettings::Get().GetLanguageRules();
    const std::vector<std::string> Natives = AvailableNativeLanguages(Active.TargetLanguage);

    if (Index < 0 || Index >= static_cast<int>(Natives.size()))
    {
        return;
    }

    ApplyLanguagePair(Active.TargetLanguage, Natives[static_cast<size_t>(Index)]);
}

void SettingsStore::ApplyLanguagePair(const std::string& TargetLanguage,
                                  const std::string& NativeLanguage)
{
    const FTLanguageRules Before = FTSettings::Get().GetLanguageRules();

    if (!FTSettings::Get().SetLanguagePair(TargetLanguage, NativeLanguage))
    {
        AppDictionary::Get().Discover();
    }

    if (!FTSettings::Get().SetLanguagePair(TargetLanguage, NativeLanguage))
    {
        SetLastError(tr("Install a dictionary for this language first."));

        return;
    }

    const FTLanguageRules& After = FTSettings::Get().GetLanguageRules();

    if (After.TargetLanguage == Before.TargetLanguage
        && After.NativeLanguage == Before.NativeLanguage
        && AppDictionary::Get().IsOpenFor(After.TargetLanguage, After.NativeLanguage))
    {
        return;
    }

    // The dictionary first. A failure here leaves the previous one open, so the setting is put back
    // rather than leaving the app reading one language and claiming another.
    if (!AppDictionary::Get().Open(After.TargetLanguage, After.NativeLanguage))
    {
        qCWarning(LogApp) << "Could not open the dictionary for"
                          << QString::fromStdString(After.TargetLanguage) << "->"
                          << QString::fromStdString(After.NativeLanguage);

        FTSettings::Get().SetLanguagePair(Before.TargetLanguage, Before.NativeLanguage);
        SetLastError(tr("Couldn't open this dictionary."));

        return;
    }

    AppDatabase::Get().ApplyActiveLanguages();

    qCInfo(LogApp) << "Setting changed: language pair ->"
                   << QString::fromStdString(After.TargetLanguage) << "->"
                   << QString::fromStdString(After.NativeLanguage);

    SetLastError({});

    emit languagesChanged();
    emit learningSettingsChanged();
    emit audioSettingsChanged();
}

int SettingsStore::GetDictionaryWordCount() const
{
    const FTDictionaryPackage* Active = AppDictionary::GetActive().GetPackage();

    return Active != nullptr ? Active->WordCount : 0;
}

QString SettingsStore::GetTargetLanguageName() const
{
    return LanguageDisplayName(FTSettings::Get().GetLanguageRules().TargetLanguage);
}

QString SettingsStore::GetNativeLanguageName() const
{
    return LanguageDisplayName(FTSettings::Get().GetLanguageRules().NativeLanguage);
}

QString SettingsStore::GetLanguagePairLabel() const
{
    // The codes rather than the names: this sits in a narrow rail, and "FR / EN" fits where
    // "French / English" does not. Upper-cased for the same reason the codes are stored lower.
    const FTLanguageRules& Rules = FTSettings::Get().GetLanguageRules();

    return QStringLiteral("%1 / %2")
        .arg(QString::fromStdString(Rules.TargetLanguage).toUpper(),
             QString::fromStdString(Rules.NativeLanguage).toUpper());
}

QString SettingsStore::GetTargetLanguageCode() const
{
    return QString::fromStdString(FTSettings::Get().GetLanguageRules().TargetLanguage);
}

void SettingsStore::playSentenceVoiceSample()
{
    if (!IsAudioEnabled() || !IsAudioAvailable())
    {
        return;
    }

    bSampleIsSentence = true;
    SampleDelay.start();
}

void SettingsStore::playVoiceSample()
{
    if (!IsAudioEnabled() || !IsAudioAvailable())
    {
        return;
    }

    bSampleIsSentence = false;

    /*
     * Held briefly rather than played at once. Clicking through voices or dragging the speed slider
     * fires this on every step, and each one is a few hundred milliseconds of synthesis that nobody
     * will hear because the next click supersedes it. Waiting for the choice to settle renders once.
     */
    SampleDelay.start();
}

void SettingsStore::playVoiceSampleNow()
{
    // No delay: the press is the whole intent.
    SampleDelay.stop();

    bSampleIsSentence = false;

    PlaySampleNow();
}

void SettingsStore::PlaySampleNow()
{
    if (!IsAudioEnabled() || !IsAudioAvailable())
    {
        return;
    }

    // In the language being learned, since that is what the voice will actually be reading.
    const std::string& Target = FTSettings::Get().GetLanguageRules().TargetLanguage;
    const QString Line = VoiceSampleLine(Target);

    if (Line.isEmpty())
    {
        qCWarning(LogApp) << "No voice sample line for" << QString::fromStdString(Target);

        return;
    }

    const float RateScale = bSampleIsSentence ? AppSpeech::Get().GetSentenceSpeed() : 1.0f;

    AppSpeech::Get().SpeakAtRate(Line, QString::fromStdString(Target), RateScale);
}

int SettingsStore::GetExamplesPerSense() const
{
    return FTSettings::Get().GetDictionaryDisplayRules().ExamplesPerSense;
}

void SettingsStore::SetExamplesPerSense(int Value)
{
    if (GetExamplesPerSense() == Value)
    {
        return;
    }

    FTSettings::Get().SetExamplesPerSense(Value);

    qCInfo(LogApp) << "Setting changed: examples per sense ->" << GetExamplesPerSense();

    emit learningSettingsChanged();
}

QStringList SettingsStore::GetWebSearchSourceNames() const
{
    QStringList Names;

    for (const FTWebSearchSource& Source : AppWebSearch::GetSources())
    {
        Names.append(QString::fromStdString(Source.Name));
    }

    return Names;
}

int SettingsStore::GetWebSearchSourceIndex() const
{
    return AppWebSearch::GetActiveSourceIndex();
}

void SettingsStore::SetWebSearchSourceIndex(int Index)
{
    const std::vector<FTWebSearchSource> Sources{AppWebSearch::GetSources()};

    if (Index < 0 || Index >= static_cast<int>(Sources.size()) || Index == GetWebSearchSourceIndex())
    {
        return;
    }

    const FTWebSearchSource& Source{Sources[static_cast<std::size_t>(Index)]};
    FTSettings::Get().SetWebSearchSource(Source.Id);

    qCInfo(LogApp) << "Setting changed: web search source ->" << QString::fromStdString(Source.Id);

    emit webSearchChanged();
}

int SettingsStore::GetDebugDayOffset() const
{
#ifdef QT_DEBUG
    return ::GetDebugDayOffset();
#else
    return 0;
#endif
}

void SettingsStore::SetDebugDayOffset(int Days)
{
#ifdef QT_DEBUG
    if (::GetDebugDayOffset() == Days)
    {
        return;
    }

    ::SetDebugDayOffset(Days);

    qCInfo(LogApp) << "Debug day offset ->" << Days << "days, today is now"
                   << GetDebugTodayText();

    emit debugTimeChanged();
#else
    Q_UNUSED(Days);
#endif
}

QString SettingsStore::GetDebugTodayText() const
{
    // Built from the day number rather than the system clock, so it shows the shifted date the
    // schedule is actually using rather than the real one.
    const QDate Epoch(1970, 1, 1);

    return Epoch.addDays(GetTodayDayNumber()).toString(Qt::ISODate);
}
