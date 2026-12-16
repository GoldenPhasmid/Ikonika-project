#include "AppTheme.h"
#include "AppLocalization.h"
#include "core/FTLog.h"
#include "core/FTSettings.h"

#include <QGuiApplication>
#include <QSettings>
#include <QStyleHints>

#if defined(Q_OS_ANDROID)
#include <QtCore/qcoreapplication_platform.h>
#include <QtCore/qjniobject.h>
#endif

namespace
{
    constexpr const char* ThemeKey = "appearance/theme";
    constexpr const char* ColourByGenderKey = "appearance/colourByGender";

    struct FThemePalette
    {
        QColor Text;
        QColor Masculine;
        QColor Feminine;
        QColor Muted;
        QColor Accent;
        QColor AccentText;
        QColor Panel;
        QColor Faint;
        QColor Sunken;
        QColor Subtle;
        QColor Outline;
        QColor Border;
        QColor Correct;
        QColor Warn;
        QColor Wrong;
        QColor Scrim;
        QColor Page;
        QColor Card;
        QColor Well;
        QVariantList CoverColours;
        QColor CoverInk;
        QColor CoverPaper;
        QColor CoverWrong;
        QColor CoverMuted;
        QColor CoverStripe;
        QColor TileWedge;
        QColor TileShadow;
        QColor ReviewBand;
        QColor ReviewInk;
        QColor ReviewDeep;
        QColor LearnBand;
        QColor LearnInk;
        QColor LearnDeep;
        qreal RingTrackAlpha;
    };

    const FThemePalette LightPalette{
        .Text = QColor("#2e2a25"),
        .Masculine = QColor("#2a6593"),
        .Feminine = QColor("#ad4860"),
        .Muted = QColor("#75716a"),
        .Accent = QColor("#3d63b0"),
        .AccentText = QColor("#ffffff"),
        .Panel = QColor("#efede5"),
        .Faint = QColor("#e4e1d7"),
        .Sunken = QColor("#e9e6dd"),
        .Subtle = QColor("#57534b"),
        .Outline = QColor("#857f72"),
        .Border = QColor("#cbc6b8"),
        .Correct = QColor("#3b7a53"),
        .Warn = QColor("#9e6c2c"),
        .Wrong = QColor("#a23a37"),
        .Scrim = QColor(0, 0, 0, 82),
        .Page = QColor("#e4e1d7"),
        .Card = QColor("#efede5"),
        .Well = QColor("#e9e6dd"),
        .CoverColours = {QColor("#8f4a48"), QColor("#8a6838"), QColor("#5d7a46"), QColor("#3a6d72"),
                         QColor("#4a5f8c"), QColor("#6b4c7c"), QColor("#7c5a6f"), QColor("#5a5652")},
        .CoverInk = QColor("#f2f0e9"),
        .CoverPaper = QColor("#262624"),
        .CoverWrong = QColor("#e5786d"),
        .CoverMuted = QColor("#6e6a64"),
        .CoverStripe = QColor(0, 0, 0, 26),
        .TileWedge = QColor(107, 74, 38, 52),
        .TileShadow = QColor(74, 56, 34, 46),
        .ReviewBand = QColor("#86aef2"),
        .ReviewInk = QColor("#10244c"),
        .ReviewDeep = QColor("#749ee6"),
        .LearnBand = QColor("#7fc79d"),
        .LearnInk = QColor("#0c3320"),
        .LearnDeep = QColor("#6fb98e"),
        .RingTrackAlpha = 0.24
    };

    const FThemePalette DarkPalette{
        .Text = QColor("#f2f0e9"),
        .Masculine = QColor("#74afdc"),
        .Feminine = QColor("#e8919f"),
        .Muted = QColor("#9c9a8f"),
        .Accent = QColor("#5b9cf8"),
        .AccentText = QColor("#000000"),
        .Panel = QColor("#262624"),
        .Faint = QColor("#30302e"),
        .Sunken = QColor("#2b2b29"),
        .Subtle = QColor("#c2c0b6"),
        .Outline = QColor("#8a887e"),
        .Border = QColor("#3a3937"),
        .Correct = QColor("#4caf7d"),
        .Warn = QColor("#d8a657"),
        .Wrong = QColor("#d9695f"),
        .Scrim = QColor(0, 0, 0, 128),
        .Page = QColor("#262624"),
        .Card = QColor("#30302e"),
        .Well = QColor("#2b2b29"),
        .CoverColours = {QColor("#7a3b3b"), QColor("#7a5a2f"), QColor("#4f6b3a"), QColor("#2f5d62"),
                         QColor("#3b4f7a"), QColor("#5b3e6b"), QColor("#6b4a5e"), QColor("#4a4744")},
        .CoverInk = QColor("#f2f0e9"),
        .CoverPaper = QColor("#262624"),
        .CoverWrong = QColor("#e5786d"),
        .CoverMuted = QColor("#45403d"),
        .CoverStripe = QColor(0, 0, 0, 38),
        .TileWedge = QColor(0, 0, 0, 38),
        .TileShadow = QColor(0, 0, 0, 0),
        .ReviewBand = QColor("#5b9cf8"),
        .ReviewInk = QColor("#0b1a33"),
        .ReviewDeep = QColor("#4a89e2"),
        .LearnBand = QColor("#4caf7d"),
        .LearnInk = QColor("#06251a"),
        .LearnDeep = QColor("#429d6f"),
        .RingTrackAlpha = 0.12
    };

    const QVariantMap FrequencyColours{
        {QStringLiteral("TOP 100"), QColor("#4caf7d")},
        {QStringLiteral("TOP 500"), QColor("#7fb356")},
        {QStringLiteral("TOP 1,000"), QColor("#a9a94a")},
        {QStringLiteral("TOP 2,000"), QColor("#c98f45")},
        {QStringLiteral("TOP 5,000"), QColor("#c9703f")},
        {QStringLiteral("TOP 10,000"), QColor("#c25a5a")},
        {QStringLiteral("TOP 20,000"), QColor("#a85a63")},
        {QStringLiteral("TOP 50,000"), QColor("#8c5a6b")}
    };

    const QVariantMap CefrColours{
        {QStringLiteral("A1"), QColor("#4caf7d")},
        {QStringLiteral("A2"), QColor("#7fb356")},
        {QStringLiteral("B1"), QColor("#c9a53f")},
        {QStringLiteral("B2"), QColor("#c98f45")},
        {QStringLiteral("C1"), QColor("#c9703f")},
        {QStringLiteral("C2"), QColor("#c25a5a")}
    };

    const FThemePalette& GetPalette(AppTheme::ETheme Theme)
    {
        return Theme == AppTheme::ETheme::Light ? LightPalette : DarkPalette;
    }

    AppTheme::ETheme ClampTheme(int Index)
    {
        switch (Index)
        {
        case static_cast<int>(AppTheme::ETheme::Light):
            return AppTheme::ETheme::Light;
        case static_cast<int>(AppTheme::ETheme::Dark):
            return AppTheme::ETheme::Dark;
        default:
            return AppTheme::ETheme::System;
        }
    }

    AppTheme::ETheme ResolveTheme(AppTheme::ETheme Mode)
    {
        if (Mode != AppTheme::ETheme::System)
        {
            return Mode;
        }

        QStyleHints* Hints = QGuiApplication::styleHints();

        if (Hints == nullptr)
        {
            return AppTheme::ETheme::Dark;
        }

#if defined(Q_OS_IOS)
        Hints->unsetColorScheme();
#endif

        return Hints->colorScheme() == Qt::ColorScheme::Light
            ? AppTheme::ETheme::Light
            : AppTheme::ETheme::Dark;
    }

#if defined(Q_OS_ANDROID)
    constexpr const char* AndroidStatusBarControllerClass =
        "com/goldenphasmid/ikonika/StatusBarController";

    void AndroidApplyStatusBarAppearance(AppTheme::ETheme Theme)
    {
        QJniObject Activity = QNativeInterface::QAndroidApplication::context();

        QJniObject::callStaticMethod<void>(AndroidStatusBarControllerClass, "applyAppearance",
            "(Landroid/content/Context;Z)V", Activity.object<jobject>(),
            static_cast<jboolean>(Theme == AppTheme::ETheme::Light));
    }

    void AndroidApplyNightMode(AppTheme::ETheme Mode)
    {
        QJniObject Activity = QNativeInterface::QAndroidApplication::context();

        QJniObject::callStaticMethod<void>("com/goldenphasmid/ikonika/AppNightMode", "apply",
            "(Landroid/content/Context;ZZ)V", Activity.object<jobject>(),
            static_cast<jboolean>(Mode == AppTheme::ETheme::System),
            static_cast<jboolean>(Mode == AppTheme::ETheme::Dark));
    }
#elif defined(Q_OS_IOS)
    void IosApplyStatusBarAppearance(AppTheme::ETheme Mode, AppTheme::ETheme Theme)
    {
        if (Mode == AppTheme::ETheme::System)
        {
            qCInfo(LogApp) << "Status bar follows the system theme, light =" << (Theme == AppTheme::ETheme::Light);
            return;
        }

        const Qt::ColorScheme Scheme = Theme == AppTheme::ETheme::Light
            ? Qt::ColorScheme::Light
            : Qt::ColorScheme::Dark;

        QGuiApplication::styleHints()->setColorScheme(Scheme);

        qCInfo(LogApp) << "Status bar follows the app theme, light =" << (Theme == AppTheme::ETheme::Light);
    }
#endif
}

AppTheme::AppTheme(QObject* Parent)
    : QObject(Parent)
{
    const QSettings Settings(FTSettings::Get().OpenStore());
    const int Stored = Settings.value(ThemeKey, static_cast<int>(ETheme::System)).toInt();

    Mode = ClampTheme(Stored);
    Theme = ResolveTheme(Mode);
    bColourByGender = Settings.value(ColourByGenderKey, true).toBool();
    bColourByVerbGroup = Settings.value("appearance/colourByVerbGroup", false).toBool();
    connect(this, &AppTheme::themeChanged, this, &AppTheme::verbColoursChanged);

    connect(&AppLocalization::Get(), &AppLocalization::languageChanged,
            this, &AppTheme::themeNamesChanged);
    connect(this, &AppTheme::themeChanged, this, &AppTheme::genderColoursChanged);
    connect(this, &AppTheme::colourByGenderChanged, this, &AppTheme::genderColoursChanged);

    if (QStyleHints* Hints = QGuiApplication::styleHints())
    {
        connect(Hints, &QStyleHints::colorSchemeChanged, this, &AppTheme::OnSystemColourSchemeChanged);
    }

#if defined(Q_OS_ANDROID)
    AndroidApplyNightMode(Mode);
    AndroidApplyStatusBarAppearance(Theme);
#elif defined(Q_OS_IOS)
    IosApplyStatusBarAppearance(Mode, Theme);
#endif

    qCInfo(LogApp) << "Theme mode" << static_cast<int>(Mode) << "resolved to" << static_cast<int>(Theme);
}

int AppTheme::GetThemeIndex() const
{
    return static_cast<int>(Mode);
}

bool AppTheme::IsDark() const
{
    return Theme == ETheme::Dark;
}

void AppTheme::SetThemeIndex(int Index)
{
    const ETheme NewMode = ClampTheme(Index);

    if (NewMode == Mode)
    {
        return;
    }

    Mode = NewMode;
    Theme = ResolveTheme(Mode);

    QSettings Settings(FTSettings::Get().OpenStore());
    Settings.setValue(ThemeKey, static_cast<int>(Mode));

#if defined(Q_OS_ANDROID)
    AndroidApplyNightMode(Mode);
    AndroidApplyStatusBarAppearance(Theme);
#elif defined(Q_OS_IOS)
    IosApplyStatusBarAppearance(Mode, Theme);
#endif

    qCInfo(LogApp) << "Theme mode set to" << static_cast<int>(Mode) << "resolved to" << static_cast<int>(Theme);

    emit themeChanged();
}

void AppTheme::OnSystemColourSchemeChanged()
{
    if (Mode != ETheme::System)
    {
        return;
    }

    const ETheme NewTheme = ResolveTheme(Mode);

    if (NewTheme == Theme)
    {
        return;
    }

    Theme = NewTheme;

#if defined(Q_OS_ANDROID)
    AndroidApplyStatusBarAppearance(Theme);
#endif

    qCInfo(LogApp) << "System colour scheme changed, theme resolved to" << static_cast<int>(Theme);

    emit themeChanged();
}

QStringList AppTheme::GetThemeNames() const
{
    return {tr("Light"), tr("Dark"), tr("System")};
}

QColor AppTheme::GetColourText() const
{
    return GetPalette(Theme).Text;
}

QColor AppTheme::GetColourMuted() const
{
    return GetPalette(Theme).Muted;
}

QColor AppTheme::GetColourAccent() const
{
    return GetPalette(Theme).Accent;
}

QColor AppTheme::GetColourAccentText() const
{
    return GetPalette(Theme).AccentText;
}

QColor AppTheme::GetColourPanel() const
{
    return GetPalette(Theme).Panel;
}

QColor AppTheme::GetColourFaint() const
{
    return GetPalette(Theme).Faint;
}

QColor AppTheme::GetColourSunken() const
{
    return GetPalette(Theme).Sunken;
}

QColor AppTheme::GetColourSubtle() const
{
    return GetPalette(Theme).Subtle;
}

QColor AppTheme::GetColourOutline() const
{
    return GetPalette(Theme).Outline;
}

QColor AppTheme::GetColourBorder() const
{
    return GetPalette(Theme).Border;
}

QColor AppTheme::GetColourCorrect() const
{
    return GetPalette(Theme).Correct;
}

QColor AppTheme::GetColourWarn() const
{
    return GetPalette(Theme).Warn;
}

QColor AppTheme::GetColourWrong() const
{
    return GetPalette(Theme).Wrong;
}

QColor AppTheme::GetColourScrim() const
{
    return GetPalette(Theme).Scrim;
}

QColor AppTheme::GetColourPage() const
{
    return GetPalette(Theme).Page;
}

QColor AppTheme::GetColourCard() const
{
    return GetPalette(Theme).Card;
}

QColor AppTheme::GetColourWell() const
{
    return GetPalette(Theme).Well;
}

QColor AppTheme::GetColourHover() const
{
    return faded(GetColourText(), GetAlphaFaint());
}

QColor AppTheme::GetColourPressed() const
{
    return faded(GetColourText(), GetAlphaSoft());
}

bool AppTheme::IsColourByGender() const
{
    return bColourByGender;
}

void AppTheme::SetColourByGender(bool bEnabled)
{
    if (bEnabled == bColourByGender)
    {
        return;
    }

    bColourByGender = bEnabled;

    QSettings Settings(FTSettings::Get().OpenStore());
    Settings.setValue(ColourByGenderKey, bColourByGender);

    qCInfo(LogApp) << "Setting changed: colour by gender ->" << bColourByGender;

    emit colourByGenderChanged();
}

QVariantList AppTheme::GetGenderColours() const
{
    const FThemePalette& Palette = GetPalette(Theme);

    if (!bColourByGender)
    {
        return {Palette.Text, Palette.Text, Palette.Text, Palette.Text, Palette.Text, Palette.Text, Palette.Text,
                Palette.Text};
    }

    return {Palette.Masculine, Palette.Feminine, Palette.Text, Palette.Text, Palette.Masculine, Palette.Feminine,
            Palette.Text, Palette.Text};
}

QVariantList AppTheme::GetCoverColours() const
{
    return GetPalette(Theme).CoverColours;
}

QVariantList AppTheme::GetBookCovers() const
{
    const auto Cover = [](const char* Paper, const char* Foil, const char* Ink)
    {
        constexpr int PaperLight{132};
        constexpr int PaperDeep{111};
        constexpr int FoilLight{112};
        constexpr int FoilDeep{114};

        return QVariantMap{{QStringLiteral("paper"), QColor(Paper)},
                           {QStringLiteral("paperLight"), QColor(Paper).lighter(PaperLight)},
                           {QStringLiteral("paperDeep"), QColor(Paper).darker(PaperDeep)},
                           {QStringLiteral("foil"), QColor(Foil)},
                           {QStringLiteral("foilLight"), QColor(Foil).lighter(FoilLight)},
                           {QStringLiteral("foilDeep"), QColor(Foil).darker(FoilDeep)},
                           {QStringLiteral("ink"), QColor(Ink)}};
    };

    return {Cover("#6b2a2a", "#d9b26f", "#f3e6d6"),
            Cover("#1f3f66", "#bcc8d6", "#eef2f7"),
            Cover("#2f4a35", "#d39a6a", "#f1e9d6"),
            Cover("#4b2e4f", "#e2b3a3", "#f6ebee")};
}

QColor AppTheme::GetColourCoverInk() const
{
    return GetPalette(Theme).CoverInk;
}

QColor AppTheme::GetColourCoverPaper() const
{
    return GetPalette(Theme).CoverPaper;
}

QColor AppTheme::GetColourCoverWrong() const
{
    return GetPalette(Theme).CoverWrong;
}

QColor AppTheme::GetColourCoverMuted() const
{
    return GetPalette(Theme).CoverMuted;
}

QColor AppTheme::GetColourCoverStripe() const
{
    return GetPalette(Theme).CoverStripe;
}

QColor AppTheme::GetColourDeckHeaderTag() const
{
    return QColor{255, 255, 255, 28};
}

QColor AppTheme::GetColourDeckHeaderCheck() const
{
    return QColor{59, 59, 59};
}

QColor AppTheme::GetColourTileWedge() const
{
    return GetPalette(Theme).TileWedge;
}

QColor AppTheme::GetColourTileShadow() const
{
    return GetPalette(Theme).TileShadow;
}

QColor AppTheme::GetColourReviewBand() const
{
    return GetPalette(Theme).ReviewBand;
}

QColor AppTheme::GetColourReviewInk() const
{
    return GetPalette(Theme).ReviewInk;
}

QColor AppTheme::GetColourReviewDeep() const
{
    return GetPalette(Theme).ReviewDeep;
}

QColor AppTheme::GetColourLearnBand() const
{
    return GetPalette(Theme).LearnBand;
}

QColor AppTheme::GetColourLearnInk() const
{
    return GetPalette(Theme).LearnInk;
}

QColor AppTheme::GetColourLearnDeep() const
{
    return GetPalette(Theme).LearnDeep;
}

qreal AppTheme::GetAlphaRingTrack() const
{
    return GetPalette(Theme).RingTrackAlpha;
}

QVariantMap AppTheme::GetFrequencyColours() const
{
    return FrequencyColours;
}

QVariantMap AppTheme::GetCefrColours() const
{
    return CefrColours;
}

QColor AppTheme::GetColourReaderMarkDark() const
{
    return QColor{0xF2, 0xBC, 0x48};
}

qreal AppTheme::GetAlphaFaint() const
{
    return 0.08;
}

qreal AppTheme::GetAlphaSoft() const
{
    return 0.12;
}

qreal AppTheme::GetAlphaMedium() const
{
    return 0.18;
}

qreal AppTheme::GetAlphaStrong() const
{
    return 0.24;
}

qreal AppTheme::GetAlphaHalf() const
{
    return 0.5;
}

qreal AppTheme::GetTileSheenLift() const
{
    return 1.25;
}

qreal AppTheme::GetTileRimLift() const
{
    return 1.6;
}

qreal AppTheme::GetOpacityDisabled() const
{
    return 0.4;
}

qreal AppTheme::GetOpacitySecondary() const
{
    return 0.7;
}

qreal AppTheme::GetOpacityHover() const
{
    return 0.85;
}

QColor AppTheme::faded(const QColor& Colour, qreal Alpha) const
{
    QColor Result{Colour};
    Result.setAlphaF(static_cast<float>(Alpha));

    return Result;
}

bool AppTheme::IsColourByVerbGroup() const
{
    return bColourByVerbGroup;
}

void AppTheme::SetColourByVerbGroup(bool bEnabled)
{
    if (bEnabled == bColourByVerbGroup)
    {
        return;
    }
    bColourByVerbGroup = bEnabled;
    QSettings Settings(FTSettings::Get().OpenStore());
    Settings.setValue("appearance/colourByVerbGroup", bEnabled);
    qCInfo(LogApp) << "Setting changed: colour by verb group ->" << bEnabled;
    emit verbColoursChanged();
}

QVariantMap AppTheme::GetVerbGroupColours() const
{
    if (!bColourByVerbGroup)
    {
        return {};
    }
    const bool bDark = IsDark();
    return {{"first", QColor(bDark ? "#79C8B8" : "#246B5D")},
            {"second", QColor(bDark ? "#E5BB76" : "#805818")},
            {"third", QColor(bDark ? "#B9A5E8" : "#70529B")},
            {"irregular", QColor(bDark ? "#EAA09A" : "#A04741")}};
}

QVariantMap AppTheme::GetVerbColours() const
{
    const bool bDark = IsDark();
    return {{"-er", QColor(bDark ? "#72c6b5" : "#226c5d")},
            {"-ar", QColor(bDark ? "#72c6b5" : "#226c5d")},
            {"-ir", QColor(bDark ? "#8db8ef" : "#305f9c")},
            {"-re", QColor(bDark ? "#c2a4e5" : "#785399")},
            {"irregular", QColor(bDark ? "#e89a96" : "#a34543")}};
}
