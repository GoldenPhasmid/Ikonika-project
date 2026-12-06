#include "AppIosKeyboard.h"

#include "core/FTLog.h"

#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

static NSString* const QtKeyboardScrollAnimationKey = @"AnimateSubLayerTransform";

static IMP OriginalSetSublayerTransform = nullptr;
static IMP OriginalAddAnimation = nullptr;

static bool IsRootViewLayer(CALayer* Layer)
{
    for (UIScene* Scene in UIApplication.sharedApplication.connectedScenes)
    {
        if (![Scene isKindOfClass:[UIWindowScene class]])
        {
            continue;
        }

        for (UIWindow* Window in static_cast<UIWindowScene*>(Scene).windows)
        {
            if (Window.rootViewController.isViewLoaded && Window.rootViewController.view.layer == Layer)
            {
                return true;
            }
        }
    }

    return false;
}

static void SetSublayerTransformUnlessKeyboardScroll(CALayer* Self, SEL Selector, CATransform3D Transform)
{
    if (!CATransform3DIsIdentity(Transform) && IsRootViewLayer(Self))
    {
        qCInfo(LogApp) << "Kept the app in place while the keyboard opens over a text field";

        return;
    }

    reinterpret_cast<void (*)(CALayer*, SEL, CATransform3D)>(OriginalSetSublayerTransform)(Self, Selector, Transform);
}

static void AddAnimationUnlessKeyboardScroll(CALayer* Self, SEL Selector, CAAnimation* Animation, NSString* Key)
{
    if ([Key isEqualToString:QtKeyboardScrollAnimationKey])
    {
        return;
    }

    reinterpret_cast<void (*)(CALayer*, SEL, CAAnimation*, NSString*)>(OriginalAddAnimation)(Self, Selector, Animation,
                                                                                            Key);
}

static IMP ReplaceLayerMethod(SEL Selector, IMP Replacement)
{
    Method Existing = class_getInstanceMethod([CALayer class], Selector);

    if (Existing == nullptr)
    {
        return nullptr;
    }

    return method_setImplementation(Existing, Replacement);
}

void AppIosKeyboard::KeepAppInPlace()
{
    if (OriginalSetSublayerTransform != nullptr)
    {
        return;
    }

    OriginalSetSublayerTransform = ReplaceLayerMethod(
        @selector(setSublayerTransform:), reinterpret_cast<IMP>(&SetSublayerTransformUnlessKeyboardScroll));
    OriginalAddAnimation = ReplaceLayerMethod(
        @selector(addAnimation:forKey:), reinterpret_cast<IMP>(&AddAnimationUnlessKeyboardScroll));

    if (OriginalSetSublayerTransform == nullptr || OriginalAddAnimation == nullptr)
    {
        qCWarning(LogApp) << "Could not stop Qt from lifting the app over the keyboard";

        return;
    }

    qCInfo(LogApp) << "The keyboard now opens over the app instead of lifting it";
}
