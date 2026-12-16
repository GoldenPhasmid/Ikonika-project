#pragma once

#include <thread>

struct ID3D11Device;

class AppGraphicsWarmup
{
public:
    AppGraphicsWarmup() = default;
    AppGraphicsWarmup(const AppGraphicsWarmup&) = delete;
    AppGraphicsWarmup& operator=(const AppGraphicsWarmup&) = delete;
    ~AppGraphicsWarmup();

    void Start();
    void Finish();

private:
    std::jthread Thread;
    ID3D11Device* Device{nullptr};
};
