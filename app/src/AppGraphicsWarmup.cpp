#include "AppGraphicsWarmup.h"

#include "core/FTLog.h"

#include <QElapsedTimer>

#include <d3d11.h>

AppGraphicsWarmup::~AppGraphicsWarmup()
{
    Finish();
}

void AppGraphicsWarmup::Start()
{
    Thread = std::jthread{[this]()
    {
        QElapsedTimer Timer;
        Timer.start();

        const HRESULT Result{D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, nullptr, 0,
                                               D3D11_SDK_VERSION, &Device, nullptr, nullptr)};

        if (FAILED(Result))
        {
            qCWarning(LogApp) << "Graphics driver warm-up failed:" << Qt::hex << static_cast<unsigned long>(Result);

            return;
        }

        qCInfo(LogApp) << "Graphics driver warmed up in" << Timer.elapsed() << "ms";
    }};
}

void AppGraphicsWarmup::Finish()
{
    if (Thread.joinable())
    {
        Thread.join();
    }

    if (Device == nullptr)
    {
        return;
    }

    Device->Release();
    Device = nullptr;
}
