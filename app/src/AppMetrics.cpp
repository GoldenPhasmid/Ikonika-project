#include "AppMetrics.h"

#include "core/FTCard.h"
#include "core/FTCardStore.h"

#include "core/FTLog.h"
#include "core/FTSettings.h"

#include <QCoreApplication>
#include <QEasingCurve>
#include <QSettings>
#include <QtCore/qglobal.h>

#if defined(Q_OS_ANDROID)
#include <QtCore/qcoreapplication_platform.h>
#include <QtCore/qjniobject.h>
#endif

namespace
{

    bool ReadMotionReduced()
    {
#if defined(Q_OS_ANDROID)
        QJniObject Context = QNativeInterface::QAndroidApplication::context();
        QJniObject Resolver = Context.callObjectMethod(
            "getContentResolver", "()Landroid/content/ContentResolver;");
        QJniObject Name = QJniObject::fromString(QStringLiteral("animator_duration_scale"));

        const jfloat Scale = QJniObject::callStaticMethod<jfloat>(
            "android/provider/Settings$Global", "getFloat",
            "(Landroid/content/ContentResolver;Ljava/lang/String;F)F",
            Resolver.object<jobject>(), Name.object<jstring>(), jfloat{1.0f});

        qCInfo(LogApp) << "system animator duration scale:" << Scale;

        return Scale <= 0.0f;
#else
        return false;
#endif
    }

    bool IsMotionReduced()
    {
        static const bool bReduced = ReadMotionReduced();

        return bReduced;
    }
}

// Every measurement below answers 0 on a phone until a ported screen has pinned it against the
// mockup it came from (tools/mobile-preview). A zero is loud: the screen visibly collapses, which
// is the point. A desktop number silently inherited by a phone screen is the mistake this exists
// to prevent, and it looks plausible enough to ship. Only borderWidth, contentPadding, the two
// radii and fontFamily carry a phone value already, because the mockups use one each throughout.

AppMetrics::AppMetrics(QObject* Parent)
    : QObject(Parent)
{
}

static bool& GetMobileLayoutState()
{
#if defined(IKONIKA_DESKTOP)
    static bool bMobile{QCoreApplication::arguments().contains(QStringLiteral("-mobile"))};
#else
    static bool bMobile{true};
#endif

    return bMobile;
}

bool IsMobileLayoutEnabled()
{
    return GetMobileLayoutState();
}

void SetMobileLayoutEnabled(bool bEnabled)
{
    GetMobileLayoutState() = bEnabled;
}

static bool& GetTabletScreenState()
{
    static bool bTablet{false};

    return bTablet;
}

bool IsTabletScreenEnabled()
{
    return GetTabletScreenState();
}

void SetTabletScreenEnabled(bool bEnabled)
{
    GetTabletScreenState() = bEnabled;
}

bool AppMetrics::IsMobileLayout() const
{
    return IsMobileLayoutEnabled();
}

bool AppMetrics::IsTouchInput() const
{
#if defined(IKONIKA_DESKTOP)
    static const bool bTouch{QCoreApplication::arguments().contains(QStringLiteral("-touch"))};

    return bTouch;
#else
    return true;
#endif
}

int AppMetrics::GetRailWidth() const
{
    return 232;
}

int AppMetrics::GetRailWidthCollapsed() const
{
    return 56;
}

int AppMetrics::GetTopBarHeight() const
{
    return IsMobileLayout() ? 56 : 64;
}

int AppMetrics::GetIconTapSize() const
{
    return IsMobileLayout() || IsTouchInput() ? 44 : 36;
}

int AppMetrics::GetContentPadding() const
{
    return IsMobileLayout() ? 16 : 32;
}

int AppMetrics::GetGapTight() const
{
    return 4;
}

int AppMetrics::GetGapSmall() const
{
    return 8;
}

int AppMetrics::GetGapCompact() const
{
    return 12;
}

int AppMetrics::GetGapWide() const
{
    return 20;
}

int AppMetrics::GetGapMedium() const
{
    return 16;
}

int AppMetrics::GetGapLarge() const
{
    return 24;
}

int AppMetrics::GetButtonHeight() const
{
    return IsTouchInput() ? 44 : 36;
}

int AppMetrics::GetButtonHeightLarge() const
{
    return IsMobileLayout() ? 48 : 44;
}

int AppMetrics::GetSearchWidth() const
{
    return IsMobileLayout() ? 0 : 280;
}

int AppMetrics::GetDictionarySearchWidth() const
{
    return IsMobileLayout() ? 0 : 560;
}

int AppMetrics::GetMaximumCardFieldLength() const
{
    return MaximumCardFieldLength;
}


int AppMetrics::GetDictionarySearchHeight() const
{
    return IsMobileLayout() ? 0 : 40;
}

int AppMetrics::GetReaderTextWidth() const
{
    // The dictionary's reading column, which is the width the wireframes give to a single column
    // of running text.
    return 560;
}

int AppMetrics::GetDictionaryFontSmall() const
{
    return 13;
}

int AppMetrics::GetDictionaryFontBody() const
{
    return IsMobileLayout() ? 14 : 16;
}

int AppMetrics::GetDictionaryFontMeta() const
{
    return 12;
}

int AppMetrics::GetDictionaryFontSubtitle() const
{
    return IsMobileLayout() ? 0 : 20;
}

int AppMetrics::GetDictionaryFontHeadline() const
{
    return IsMobileLayout() ? 32 : 36;
}

int AppMetrics::GetDictionaryFontTitle() const
{
    return 24;
}

int AppMetrics::GetBorderWidth() const
{
    return 1;
}

int AppMetrics::GetCardRadius() const
{
    // Square on desktop by wireframe, and unpinned on a phone: the mockups round by role rather
    // than by "card", so a ported screen asks for radiusSmall or radiusMedium instead.
    return 0;
}

int AppMetrics::GetCardPadding() const
{
    return IsMobileLayout() ? 20 : 24;
}

int AppMetrics::GetRadiusSmall() const
{
    return 6;
}

int AppMetrics::GetRadiusLarge() const
{
    return IsMobileLayout() ? 20 : 12;
}

int AppMetrics::GetRadiusMedium() const
{
    return 8;
}

QString AppMetrics::GetFontFamily() const
{
    return QStringLiteral("Inter");
}

QString AppMetrics::GetBookFontFamily() const
{
    return QStringLiteral("EB Garamond");
}

int AppMetrics::GetFontMeta() const
{
    return 12;
}

int AppMetrics::GetFontMicro() const
{
    return 11;
}

int AppMetrics::GetFontSmall() const
{
    return 13;
}

int AppMetrics::GetFontBody() const
{
    return 14;
}

int AppMetrics::GetFontLabel() const
{
    return 15;
}

int AppMetrics::GetFontLead() const
{
    return 20;
}

int AppMetrics::GetFontSubtitle() const
{
    return 18;
}

int AppMetrics::GetFontTitle() const
{
    return IsMobileLayout() ? 17 : 22;
}

int AppMetrics::GetFontHeadline() const
{
    return 28;
}

qreal AppMetrics::GetTrackingWide() const
{
    return 1.0;
}

int AppMetrics::GetSessionCardWidth() const
{
    return IsMobileLayout() ? 0 : 792;
}

int AppMetrics::GetSessionCardHeight() const
{
    return IsMobileLayout() ? 0 : 550;
}

qreal AppMetrics::GetSessionCardScale() const
{
    return IsMobileLayout() ? 1.0 : 1.25;
}

int AppMetrics::GetSessionWordSize() const
{
    return IsMobileLayout() ? 48 : 52;
}

int AppMetrics::GetSessionTranslationSize() const
{
    return 24;
}

int AppMetrics::GetStatValueSize() const
{
    return IsMobileLayout() ? 24 : 28;
}

int AppMetrics::GetSessionAnswerSize() const
{
    return 40;
}

int AppMetrics::GetSessionDefinitionSize() const
{
    return 15;
}

int AppMetrics::GetSessionOptionSize() const
{
    return 17;
}

int AppMetrics::GetSessionInputSize() const
{
    return 20;
}

int AppMetrics::GetMasteryDotSize() const
{
    return 10;
}

int AppMetrics::GetProgressBarHeight() const
{
    return 4;
}

int AppMetrics::GetStatBoxHeight() const
{
    return 81;
}

int AppMetrics::GetPreviewFieldHeight() const
{
    return 37;
}

int AppMetrics::GetChipListSpacing() const
{
    return 6;
}

int AppMetrics::GetOptionCellMinimumHeight() const
{
    return 90;
}

int AppMetrics::GetExerciseAdvanceDelayCorrect() const
{
    return 800;
}

int AppMetrics::GetExerciseAdvanceSpeechLimit() const
{
    return 8000;
}

int AppMetrics::GetMotion(int Milliseconds) const
{
    if (IsMotionReduced() || (!IsMobileLayoutEnabled() && !AreTransitionsEnabled()))
    {
        return 0;
    }

    return Milliseconds;
}

int AppMetrics::GetMotionFast() const
{
    return GetMotion(90);
}

int AppMetrics::GetMotionBase() const
{
    return GetMotion(160);
}

int AppMetrics::GetMotionSlow() const
{
    return GetMotion(240);
}

int AppMetrics::GetMotionTransition() const
{
    return AreTransitionsEnabled() ? GetMotionSlow() : 0;
}

int AppMetrics::GetMotionReveal() const
{
    return GetMotion(720);
}

int AppMetrics::GetMotionMorph() const
{
    return GetMotion(420);
}

int AppMetrics::GetMotionPage() const
{
    return GetMotion(420);
}

bool AppMetrics::AreTransitionsEnabled() const
{
    return FTSettings::Get().GetTransitionsEnabled();
}

void AppMetrics::SetTransitionsEnabled(bool bValue)
{
    if (AreTransitionsEnabled() == bValue)
    {
        return;
    }

    FTSettings::Get().SetTransitionsEnabled(bValue);

    qCInfo(LogApp) << "animated transitions" << (bValue ? "enabled" : "disabled");

    emit transitionsEnabledChanged();
}

int AppMetrics::GetMotionEasing() const
{
    return QEasingCurve::OutCubic;
}

int AppMetrics::GetMotionTravel() const
{
    return 30;
}

int AppMetrics::GetMotionShake() const
{
    return 8;
}

qreal AppMetrics::GetMotionWiggle() const
{
    return 2.5;
}

int AppMetrics::GetPlayButtonSize() const
{
    return 80;
}


int AppMetrics::GetWindowWidth() const
{
    return IsMobileLayout() ? 0 : 1280;
}

int AppMetrics::GetWindowHeight() const
{
    return IsMobileLayout() ? 0 : 800;
}

int AppMetrics::GetWindowMinimumWidth() const
{
    return IsMobileLayout() ? 0 : 960;
}

int AppMetrics::GetWindowMinimumHeight() const
{
    return IsMobileLayout() ? 0 : 640;
}

int AppMetrics::GetContentWidthWide() const
{
    return 1120;
}

int AppMetrics::GetContentWidthNarrow() const
{
    return 720;
}

int AppMetrics::GetColumnMaximumWidth() const
{
    return 600;
}

int AppMetrics::GetShellMaximumWidth() const
{
    return GetColumnMaximumWidth() + GetContentPadding() * 2;
}

int AppMetrics::GetListPaneWidth() const
{
    return 400;
}

int AppMetrics::GetNavItemHeight() const
{
    return IsMobileLayout() ? 0 : IsTouchInput() ? 48 : 40;
}

int AppMetrics::GetIconSize() const
{
    return IsMobileLayout() ? 20 : 16;
}

int AppMetrics::GetSheetActionIconSize() const
{
    return 24;
}

int AppMetrics::GetIconSizeSmall() const
{
    return 14;
}

int AppMetrics::GetListRowHeight() const
{
    return 56;
}

int AppMetrics::GetChipHeight() const
{
    return IsMobileLayout() ? 36 : IsTouchInput() ? 40 : 32;
}

int AppMetrics::GetBadgeHeight() const
{
    return 22;
}

int AppMetrics::GetProgressRingSize() const
{
    return 26;
}

int AppMetrics::GetProgressRingStroke() const
{
    return 3;
}

int AppMetrics::GetDialogWidth() const
{
    return IsMobileLayout() ? 0 : 520;
}

int AppMetrics::GetPopoverWidth() const
{
    return 300;
}

int AppMetrics::GetTextAreaHeight() const
{
    return IsMobileLayout() ? 0 : 96;
}

int AppMetrics::GetQuickAddWidth() const
{
    return IsMobileLayout() ? 0 : 420;
}

int AppMetrics::GetQuickAddHeight() const
{
    return IsMobileLayout() ? 0 : 480;
}

int AppMetrics::GetQuickAddMinimumWidth() const
{
    return IsMobileLayout() ? 0 : 400;
}

int AppMetrics::GetQuickAddMinimumHeight() const
{
    return IsMobileLayout() ? 0 : 320;
}

int AppMetrics::GetQuickAddSearchDelay() const
{
    return 300;
}

int AppMetrics::GetKeyboardReleaseDelay() const
{
    return 400;
}

qreal AppMetrics::GetQuickAddInputShare() const
{
    return 0.4;
}

int AppMetrics::GetQuickAddFocusGrace() const
{
    return 200;
}

int AppMetrics::GetHeroFigureSize() const
{
    return IsMobileLayout() ? 32 : 44;
}

int AppMetrics::GetSessionTileHeight() const
{
    return IsMobileLayout() ? 72 : 120;
}

int AppMetrics::GetSessionTileHeightCompact() const
{
    return IsMobileLayout() ? 56 : 64;
}

int AppMetrics::GetGoalRingSize() const
{
    return IsMobileLayout() ? 104 : 152;
}

int AppMetrics::GetGoalRingStroke() const
{
    return IsMobileLayout() ? 8 : 12;
}

int AppMetrics::GetGoalRingGap() const
{
    return IsMobileLayout() ? 2 : 3;
}

int AppMetrics::GetWelcomeRingSize() const
{
    return IsMobileLayout() ? 0 : 304;
}

int AppMetrics::GetWelcomeGreetingSize() const
{
    return IsMobileLayout() ? 0 : 40;
}

int AppMetrics::GetTodayRingSize() const
{
    return IsMobileLayout() ? 0 : 124;
}

int AppMetrics::GetTodayRingStroke() const
{
    return IsMobileLayout() ? 0 : 10;
}

int AppMetrics::GetTodayRingGap() const
{
    return IsMobileLayout() ? 0 : 4;
}

int AppMetrics::GetTodayRingFigure() const
{
    return IsMobileLayout() ? 0 : 38;
}

int AppMetrics::GetTodayInsetX() const
{
    return IsMobileLayout() ? 0 : 18;
}

int AppMetrics::GetTodayInsetY() const
{
    return IsMobileLayout() ? 0 : 14;
}

int AppMetrics::GetTodayLabelHeight() const
{
    return IsMobileLayout() ? 0 : 14;
}

int AppMetrics::GetTodayDayGap() const
{
    return IsMobileLayout() ? 0 : 18;
}

int AppMetrics::GetTodayNameGap() const
{
    return IsMobileLayout() ? 0 : 6;
}

int AppMetrics::GetTodayLinkGap() const
{
    return IsMobileLayout() ? 0 : 22;
}

int AppMetrics::GetTodayLinkReach() const
{
    return IsMobileLayout() ? 0 : 36;
}

int AppMetrics::GetTodayLinkGlow() const
{
    return IsMobileLayout() ? 0 : 48;
}

int AppMetrics::GetTodayColumnGap() const
{
    return IsMobileLayout() ? 0 : 32;
}

int AppMetrics::GetTodayPrimaryWidth() const
{
    return IsMobileLayout() ? 0 : 440;
}

int AppMetrics::GetTodaySessionsWidth() const
{
    return IsMobileLayout() ? 0 : 304;
}

int AppMetrics::GetTodayTileGap() const
{
    return IsMobileLayout() ? 0 : 10;
}

int AppMetrics::GetTodaySessionGap() const
{
    return IsMobileLayout() ? 0 : 6;
}

qreal AppMetrics::GetTodayMarkHoverScale() const
{
    return 1.12;
}

qreal AppMetrics::GetTodayCatAspect() const
{
    return 676.0 / 1214.0;
}

qreal AppMetrics::GetLufiAspect() const
{
    return 535.0 / 675.0;
}

qreal AppMetrics::GetTodayBookAspect() const
{
    return 484.0 / 126.0;
}

qreal AppMetrics::GetTodayMaximumZoom() const
{
    return 1.25;
}

int AppMetrics::GetTodayMaximumWidth() const
{
    return IsMobileLayout() ? 0 : 1100;
}

int AppMetrics::GetTodayMaximumHeight() const
{
    return IsMobileLayout() ? 0 : 680;
}

int AppMetrics::GetWeekDayCellSize() const
{
    return IsMobileLayout() ? 0 : 38;
}

int AppMetrics::GetWeekRingSize() const
{
    return IsMobileLayout() ? 0 : 28;
}

int AppMetrics::GetWeekRingStroke() const
{
    return IsMobileLayout() ? 0 : 3;
}

int AppMetrics::GetWeekRingGap() const
{
    return IsMobileLayout() ? 0 : 2;
}

int AppMetrics::GetFocusRingWidth() const
{
    return 2;
}

int AppMetrics::GetScrollBarWidth() const
{
    return 8;
}

int AppMetrics::GetKeyHintSize() const
{
    return 22;
}

int AppMetrics::GetSliderTickSpacing() const
{
    return IsMobileLayout() ? 0 : 16;
}

int AppMetrics::GetToastWidth() const
{
    return IsMobileLayout() ? 0 : 360;
}

int AppMetrics::GetSettingsControlWidth() const
{
    return IsMobileLayout() ? 0 : 220;
}

int AppMetrics::GetRowProgressWidth() const
{
    return IsMobileLayout() ? 0 : 64;
}

int AppMetrics::GetCategoryPaneWidth() const
{
    return IsMobileLayout() ? 170 : 260;
}

int AppMetrics::GetCoverTileMinimumWidth() const
{
    return IsMobileLayout() ? 170 : 260;
}

int AppMetrics::GetDeckHeaderRoomyHeight() const
{
    return IsMobileLayout() ? 0 : 680;
}

int AppMetrics::GetDeckBadgeSize() const
{
    return 64;
}

int AppMetrics::GetDeckBadgeSizeCompact() const
{
    return 56;
}

int AppMetrics::GetDeckStripeWidth() const
{
    return 350;
}

int AppMetrics::GetFontDeckName() const
{
    return 24;
}

int AppMetrics::GetDeckHeaderFrameWidth() const
{
    return 784;
}

int AppMetrics::GetDeckHeaderStackWidth() const
{
    return 600;
}

int AppMetrics::GetDeckHeaderRadius() const
{
    return 7;
}

int AppMetrics::GetDeckHeaderSymbolSize() const
{
    return 48;
}

int AppMetrics::GetDeckHeaderActionWidth() const
{
    return 150;
}

int AppMetrics::GetDeckHeaderActionIconSize() const
{
    return 18;
}

int AppMetrics::GetDeckHeaderTagHeight() const
{
    return 36;
}

int AppMetrics::GetDeckHeaderTagIconSize() const
{
    return 16;
}

int AppMetrics::GetDeckHeaderCheckRadius() const
{
    return 2;
}

qreal AppMetrics::GetDeckHeaderIconStrokeWidth() const
{
    return 1.65;
}

qreal AppMetrics::GetDeckHeaderTitleLeading() const
{
    return 1.2;
}

qreal AppMetrics::GetDeckHeaderDescriptionLeading() const
{
    return 1.4;
}

int AppMetrics::GetVocabularySegmentHeight() const
{
    return 48;
}

int AppMetrics::GetListSearchMinimumWidth() const
{
    return 140;
}

int AppMetrics::GetBookTileMinimumWidth() const
{
    return IsMobileLayout() ? 110 : 170;
}

qreal AppMetrics::GetBookCoverAspect() const
{
    return 1.5;
}

qreal AppMetrics::GetBookCoverInset() const
{
    return 0.082;
}

qreal AppMetrics::GetBookTextWidth() const
{
    return 0.74;
}

qreal AppMetrics::GetBookTitleScale() const
{
    return 0.13;
}

qreal AppMetrics::GetBookTitleMinimumScale() const
{
    return 0.088;
}

qreal AppMetrics::GetBookTitleLineHeight() const
{
    return 0.86;
}

qreal AppMetrics::GetBookAuthorScale() const
{
    return 0.068;
}

qreal AppMetrics::GetBookSpineWidth() const
{
    return 0.018;
}

qreal AppMetrics::GetBookBandTop() const
{
    return 0.337;
}

qreal AppMetrics::GetBookBandHeight() const
{
    return 0.251;
}

qreal AppMetrics::GetBookBandRise() const
{
    return 0.353;
}

qreal AppMetrics::GetBookBandLine() const
{
    return 0.0044;
}

qreal AppMetrics::GetBookBandHairline() const
{
    return 0.016;
}

int AppMetrics::GetBookRingSize() const
{
    return 54;
}

int AppMetrics::GetBookRingStroke() const
{
    return 4;
}

int AppMetrics::GetBookLevelSize() const
{
    return IsMobileLayout() ? 30 : 24;
}

int AppMetrics::GetBookLevelFont() const
{
    return IsMobileLayout() ? 16 : 13;
}

int AppMetrics::GetBookOverviewWidth() const
{
    return 1104;
}

int AppMetrics::GetBookOverviewHeight() const
{
    return 744;
}

int AppMetrics::GetBookOverviewCoverWidth() const
{
    return 212;
}

int AppMetrics::GetHoldDuration() const
{
    return 900;
}

qreal AppMetrics::GetReaderTileAspect() const
{
    return 1.7;
}

qreal AppMetrics::GetReaderPageAspect() const
{
    return 0.707;
}

int AppMetrics::GetSwitchGlyphSize() const
{
    return IsMobileLayout() ? 40 : 48;
}

int AppMetrics::GetReaderOpenIconSize() const
{
    return IsMobileLayout() ? 26 : 32;
}

int AppMetrics::GetReaderOpenPlusSize() const
{
    return IsMobileLayout() ? 39 : 48;
}

int AppMetrics::GetCoverRadius() const
{
    return IsMobileLayout() ? 10 : 12;
}

int AppMetrics::GetCoverProgressHeight() const
{
    return IsMobileLayout() ? 3 : 4;
}

qreal AppMetrics::GetCoverHoverScale() const
{
    return 1.03;
}

int AppMetrics::GetBookRadius() const
{
    return 4;
}

int AppMetrics::GetBookTitleSize() const
{
    return 36;
}

qreal AppMetrics::GetShelfRecedeScale() const
{
    return 0.98;
}

qreal AppMetrics::GetCoverStripeBottomStart() const
{
    return 0.14;
}

qreal AppMetrics::GetCoverStripeBottomEnd() const
{
    return 0.47;
}

qreal AppMetrics::GetCoverStripeRightStart() const
{
    return 0.22;
}

qreal AppMetrics::GetCoverStripeRightEnd() const
{
    return 0.53;
}

qreal AppMetrics::GetSessionTileBandWidth() const
{
    return 0.6;
}

qreal AppMetrics::GetSessionTileBandTop() const
{
    return 0.14;
}

int AppMetrics::GetTileShadowOffsetX() const
{
    return 2;
}

int AppMetrics::GetTileShadowOffsetY() const
{
    return 4;
}

int AppMetrics::GetTileShadowBlur() const
{
    return 16;
}

qreal AppMetrics::GetSessionTileBandSlope() const
{
    return 2.0;
}

qreal AppMetrics::GetPickTopFill() const
{
    return 0.5;
}

int AppMetrics::GetResultTileMinimumWidth() const
{
    return 220;
}

int AppMetrics::GetFontPickTitle() const
{
    return IsMobileLayout() ? 26 : 34;
}

int AppMetrics::GetReaderRowHeight() const
{
    return 68;
}

int AppMetrics::GetReaderRowCoverWidth() const
{
    return 68;
}

int AppMetrics::GetReaderContentsWidth() const
{
    return 260;
}

int AppMetrics::GetCoverGridWidth() const
{
    return 1600;
}

int AppMetrics::GetDeckIconSize() const
{
    return 26;
}

int AppMetrics::GetNewDeckIconSize() const
{
    return IsMobileLayout() ? 36 : 44;
}

int AppMetrics::GetCategoryDotSize() const
{
    return 8;
}

int AppMetrics::GetAvatarSize() const
{
    return IsMobileLayout() ? 0 : 48;
}

int AppMetrics::GetAvatarSizeSmall() const
{
    return IsMobileLayout() ? 0 : 32;
}

int AppMetrics::GetStudyCellSize() const
{
    return 24;
}

int AppMetrics::GetToggleChipHeight() const
{
    return IsMobileLayout() ? 0 : 64;
}

int AppMetrics::GetTooltipDelay() const
{
    return IsMobileLayout() ? 0 : 400;
}

int AppMetrics::GetToastDuration() const
{
    return IsMobileLayout() ? 0 : 4800;
}

int AppMetrics::GetMenuWidth() const
{
    return 200;
}

int AppMetrics::GetPopoverListHeight() const
{
    return 420;
}

int AppMetrics::GetDialogListHeight() const
{
    return IsMobileLayout() ? 0 : 280;
}

int AppMetrics::GetTwoColumnMinimumWidth() const
{
    return 520;
}

int AppMetrics::GetListMarkerWidth() const
{
    return 22;
}

int AppMetrics::GetCompleteBadgeSize() const
{
    return IsMobileLayout() ? 0 : 80;
}

int AppMetrics::GetCompleteGlyphSize() const
{
    return IsMobileLayout() ? 0 : 44;
}

qreal AppMetrics::GetIconStrokeWidth() const
{
    return 1.5;
}

qreal AppMetrics::GetDashStrokeWidth() const
{
    return IsMobileLayout() ? 0 : 1.5;
}

qreal AppMetrics::GetDashLength() const
{
    return IsMobileLayout() ? 0 : 2.0;
}

int AppMetrics::GetSelectionBarWidth() const
{
    return 3;
}

int AppMetrics::GetSelectionBarHeight() const
{
    return 24;
}

int AppMetrics::GetTabHeight() const
{
    return IsMobileLayout() ? 44 : 36;
}

int AppMetrics::GetFontTab() const
{
    return 16;
}

int AppMetrics::GetTabIndicatorHeight() const
{
    return 2;
}


int AppMetrics::GetExplainPaneWidth() const
{
    return IsMobileLayout() ? 0 : 280;
}

int AppMetrics::GetReaderSettingsWidth() const
{
    return IsMobileLayout() ? 0 : 360;
}

int AppMetrics::GetReaderPageMargin() const
{
    return IsMobileLayout() ? 0 : 24;
}

int AppMetrics::GetReaderPageWidth() const
{
    return IsMobileLayout() ? 0 : 880;
}

int AppMetrics::GetReaderWheelStep() const
{
    return IsMobileLayout() ? 0 : 120;
}

int AppMetrics::GetReaderAutoscrollDeadZone() const
{
    return 12;
}

qreal AppMetrics::GetReaderAutoscrollSpeed() const
{
    return 6.0;
}

int AppMetrics::GetReaderLookupWordLimit() const
{
    return 3;
}

qreal AppMetrics::GetReaderTranslationWidthShare() const
{
    return 0.5;
}

bool AppMetrics::IsTabletScreen() const
{
    return IsTabletScreenEnabled();
}

int AppMetrics::GetReaderPopupWidth() const
{
    return IsMobileLayout() ? 240 : 360;
}

int AppMetrics::GetReaderAutoscrollAnchorSize() const
{
    return 28;
}

qreal AppMetrics::GetReaderImageHeightShare() const
{
    return 0.8;
}

int AppMetrics::GetReaderEndSpace() const
{
    return 80;
}

int AppMetrics::GetReaderCropPadding() const
{
    return IsMobileLayout() ? 0 : 8;
}

int AppMetrics::GetReaderPositionWidth() const
{
    return IsMobileLayout() ? 0 : 88;
}

int AppMetrics::GetReaderBarHeight() const
{
    return IsMobileLayout() ? 0 : 52;
}

int AppMetrics::GetReaderSaveDelay() const
{
    return 800;
}

qreal AppMetrics::GetReaderZoomStep() const
{
    return 1.2;
}

qreal AppMetrics::GetReaderMinimumZoom() const
{
    return 0.25;
}

qreal AppMetrics::GetReaderMaximumZoom() const
{
    return 8.0;
}

int AppMetrics::GetBrandTitleSize() const
{
    return IsMobileLayout() ? 0 : 56;
}

int AppMetrics::GetSessionProgressHeight() const
{
    return IsMobileLayout() ? 0 : 56;
}

int AppMetrics::GetStageSegmentWidth() const
{
    return IsMobileLayout() ? 0 : 32;
}

qreal AppMetrics::GetTriagePaneShare() const
{
    return IsMobileLayout() ? 0.0 : 0.16;
}

int AppMetrics::GetActionButtonWidth() const
{
    return IsMobileLayout() ? 0 : 200;
}

int AppMetrics::GetFlagWidth() const
{
    return IsMobileLayout() ? 48 : 64;
}

int AppMetrics::GetFlagWidthSmall() const
{
    return IsMobileLayout() ? 0 : 24;
}

int AppMetrics::GetSelectedBorderWidth() const
{
    return 2;
}

int AppMetrics::GetLanguageChoiceWidth() const
{
    return IsMobileLayout() ? 0 : 152;
}

int AppMetrics::GetTriageWordSize() const
{
    return IsMobileLayout() ? 0 : 44;
}

int AppMetrics::GetRankTrackWidth() const
{
    return IsMobileLayout() ? 32 : 40;
}

int AppMetrics::GetRankHandleSize() const
{
    return 6;
}

int AppMetrics::GetWaveformButtonWidth() const
{
    return IsMobileLayout() ? 0 : 320;
}

int AppMetrics::GetWaveformButtonHeight() const
{
    return IsMobileLayout() ? 0 : 64;
}

int AppMetrics::GetWaveformBarWidth() const
{
    return IsMobileLayout() ? 0 : 3;
}

int AppMetrics::GetWaveformBarMinimumHeight() const
{
    return IsMobileLayout() ? 0 : 4;
}

int AppMetrics::GetWaveformCycle() const
{
    return 700;
}

int AppMetrics::GetExerciseAnswerHeight() const
{
    return IsMobileLayout() ? 0 : 160;
}

int AppMetrics::GetExercisePromptHeight() const
{
    return IsMobileLayout() ? 0 : 168;
}

int AppMetrics::GetSentenceMinimumSize() const
{
    return 18;
}

int AppMetrics::GetSentenceNativeSize() const
{
    return 20;
}

int AppMetrics::GetSentenceNativeMinimumSize() const
{
    return 16;
}

int AppMetrics::GetTileRowLimit() const
{
    return 3;
}

int AppMetrics::GetExercisePromptHeightCompact() const
{
    return IsMobileLayout() ? 0 : 52;
}

int AppMetrics::GetAnswerLineCount() const
{
    return 2;
}

int AppMetrics::GetRevealLineCount() const
{
    return 3;
}

int AppMetrics::GetDefinitionLineCount() const
{
    return 3;
}

int AppMetrics::GetAnswerSlotHeight() const
{
    return IsMobileLayout() ? 0 : 64;
}

int AppMetrics::GetOptionCellHeight() const
{
    return IsMobileLayout() ? 0 : 72;
}

int AppMetrics::GetMatchCellHeight() const
{
    return IsMobileLayout() ? 0 : 60;
}

int AppMetrics::GetMatchCellHeightCompact() const
{
    return IsMobileLayout() ? 0 : 46;
}

int AppMetrics::GetFormCellHeight() const
{
    return 48;
}
