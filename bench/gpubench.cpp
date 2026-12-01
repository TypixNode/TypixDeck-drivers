// SPDX-License-Identifier: BSD-2-Clause-Patent
// TypixDeck GPU bench: same D3D11 scene on the hardware adapter (Pi 5 V3D)
// or on WARP (CPU), on screen (vsync-limited Present) or off screen
// (render to texture, wait for completion each frame = real throughput).
//
//   gpubench.exe hw|warp onscreen|offscreen <seconds> <result-file>
//
// Scene per frame: clear 1024x768, then QUADS textured quads (64x64 px,
// 256x256 RGBA texture, pixel shader = texture * vertex colour), issued as
// DRAWS draw calls. Appends one CSV line to <result-file>:
//   adapter,mode,description,featurelevel,seconds,frames,fps,avg_ms,p95_ms,draws_per_s,mpix_per_s,cpu_s,cpu_pct_of_one_core
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <d3d11.h>
#include <dxgi.h>
#include <d3dcompiler.h>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>
#include <algorithm>
#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "dxgi.lib")
#pragma comment(lib, "d3dcompiler.lib")
#pragma comment(lib, "user32.lib")

static const UINT W = 1024, H = 768, QUADS = 2000, DRAWS = 20, QUAD_PX = 64;
struct Vertex { float x, y, u, v; float r, g, b, a; };

static const char *kShader =
    "Texture2D t : register(t0); SamplerState s : register(s0);\n"
    "struct V { float4 p : SV_Position; float2 uv : TEXCOORD0; float4 c : COLOR0; };\n"
    "V vs(float2 p : POSITION, float2 uv : TEXCOORD0, float4 c : COLOR0) { V o; o.p = float4(p, 0, 1); o.uv = uv; o.c = c; return o; }\n"
    "float4 ps(V i) : SV_Target { return t.Sample(s, i.uv) * i.c; }\n";

static LRESULT CALLBACK WndProc(HWND h, UINT m, WPARAM w, LPARAM l) {
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcW(h, m, w, l);
}
static void Fail(FILE *out, const char *adapter, const char *mode, const char *what, HRESULT hr) {
    if (out) { fprintf(out, "%s,%s,ERROR %s hr=0x%08lx,,,,,,,,,,\n", adapter, mode, what, (unsigned long)hr); fclose(out); }
    ExitProcess(1);
}
static double CpuSeconds() {
    FILETIME c, e, k, u; GetProcessTimes(GetCurrentProcess(), &c, &e, &k, &u);
    ULARGE_INTEGER a, b; a.LowPart = k.dwLowDateTime; a.HighPart = k.dwHighDateTime; b.LowPart = u.dwLowDateTime; b.HighPart = u.dwHighDateTime;
    return (a.QuadPart + b.QuadPart) / 1e7;
}

int wmain(int argc, wchar_t **argv) {
    if (argc < 5) return 2;
    bool warp = _wcsicmp(argv[1], L"warp") == 0, onscreen = _wcsicmp(argv[2], L"onscreen") == 0;
    double seconds = _wtof(argv[3]);
    FILE *out = _wfopen(argv[4], L"a");
    const char *an = warp ? "warp" : "hw", *mn = onscreen ? "onscreen" : "offscreen";

    HWND hwnd = nullptr;
    if (onscreen) {
        WNDCLASSW wc = {}; wc.lpfnWndProc = WndProc; wc.hInstance = GetModuleHandleW(nullptr); wc.lpszClassName = L"TypixGpuBench";
        wc.hCursor = LoadCursor(nullptr, IDC_ARROW); RegisterClassW(&wc);
        hwnd = CreateWindowExW(WS_EX_TOPMOST, wc.lpszClassName, L"TypixDeck GPU bench", WS_POPUP | WS_VISIBLE, 0, 0, W, H, nullptr, nullptr, wc.hInstance, nullptr);
        if (!hwnd) Fail(out, an, mn, "CreateWindow", HRESULT_FROM_WIN32(GetLastError()));
    }
    D3D_FEATURE_LEVEL levels[] = { D3D_FEATURE_LEVEL_10_0 }, got = {};
    ID3D11Device *dev = nullptr; ID3D11DeviceContext *ctx = nullptr; IDXGISwapChain *swap = nullptr;
    HRESULT hr;
    if (onscreen) {
        DXGI_SWAP_CHAIN_DESC sd = {}; sd.BufferCount = 1; sd.BufferDesc.Width = W; sd.BufferDesc.Height = H;
        sd.BufferDesc.Format = DXGI_FORMAT_B8G8R8A8_UNORM; sd.BufferUsage = DXGI_USAGE_RENDER_TARGET_OUTPUT;
        sd.OutputWindow = hwnd; sd.SampleDesc.Count = 1; sd.Windowed = TRUE; sd.SwapEffect = DXGI_SWAP_EFFECT_DISCARD;
        hr = D3D11CreateDeviceAndSwapChain(nullptr, warp ? D3D_DRIVER_TYPE_WARP : D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, levels, 1,
                                           D3D11_SDK_VERSION, &sd, &swap, &dev, &got, &ctx);
    } else {
        hr = D3D11CreateDevice(nullptr, warp ? D3D_DRIVER_TYPE_WARP : D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, levels, 1,
                               D3D11_SDK_VERSION, &dev, &got, &ctx);
    }
    if (FAILED(hr)) Fail(out, an, mn, "CreateDevice", hr);
    char desc[128] = "?";
    { IDXGIDevice *dd = nullptr; IDXGIAdapter *ad = nullptr; DXGI_ADAPTER_DESC d = {};
      if (SUCCEEDED(dev->QueryInterface(__uuidof(IDXGIDevice), (void **)&dd)) && SUCCEEDED(dd->GetAdapter(&ad)) && SUCCEEDED(ad->GetDesc(&d)))
          WideCharToMultiByte(CP_UTF8, 0, d.Description, -1, desc, sizeof(desc), nullptr, nullptr);
      for (char *p = desc; *p; ++p) if (*p == ',') *p = ' ';
      if (ad) ad->Release(); if (dd) dd->Release(); }

    ID3D11Texture2D *rtTex = nullptr; ID3D11RenderTargetView *rtv = nullptr;
    if (onscreen) hr = swap->GetBuffer(0, __uuidof(ID3D11Texture2D), (void **)&rtTex);
    else { D3D11_TEXTURE2D_DESC td = {}; td.Width = W; td.Height = H; td.MipLevels = 1; td.ArraySize = 1; td.Format = DXGI_FORMAT_B8G8R8A8_UNORM;
           td.SampleDesc.Count = 1; td.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE; hr = dev->CreateTexture2D(&td, nullptr, &rtTex); }
    if (FAILED(hr)) Fail(out, an, mn, "RenderTarget", hr);
    if (FAILED(hr = dev->CreateRenderTargetView(rtTex, nullptr, &rtv))) Fail(out, an, mn, "RTV", hr);

    ID3DBlob *vsb = nullptr, *psb = nullptr, *err = nullptr;
    if (FAILED(hr = D3DCompile(kShader, strlen(kShader), "bench", nullptr, nullptr, "vs", "vs_4_0", 0, 0, &vsb, &err))) Fail(out, an, mn, "D3DCompile vs", hr);
    if (FAILED(hr = D3DCompile(kShader, strlen(kShader), "bench", nullptr, nullptr, "ps", "ps_4_0", 0, 0, &psb, &err))) Fail(out, an, mn, "D3DCompile ps", hr);
    ID3D11VertexShader *vs = nullptr; ID3D11PixelShader *ps = nullptr; ID3D11InputLayout *il = nullptr;
    if (FAILED(hr = dev->CreateVertexShader(vsb->GetBufferPointer(), vsb->GetBufferSize(), nullptr, &vs))) Fail(out, an, mn, "VS", hr);
    if (FAILED(hr = dev->CreatePixelShader(psb->GetBufferPointer(), psb->GetBufferSize(), nullptr, &ps))) Fail(out, an, mn, "PS", hr);
    D3D11_INPUT_ELEMENT_DESC ie[] = {
        {"POSITION", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 0, D3D11_INPUT_PER_VERTEX_DATA, 0},
        {"TEXCOORD", 0, DXGI_FORMAT_R32G32_FLOAT, 0, 8, D3D11_INPUT_PER_VERTEX_DATA, 0},
        {"COLOR", 0, DXGI_FORMAT_R32G32B32A32_FLOAT, 0, 16, D3D11_INPUT_PER_VERTEX_DATA, 0}};
    if (FAILED(hr = dev->CreateInputLayout(ie, 3, vsb->GetBufferPointer(), vsb->GetBufferSize(), &il))) Fail(out, an, mn, "InputLayout", hr);

    std::vector<Vertex> verts; verts.reserve(QUADS * 6); srand(1234);
    for (UINT q = 0; q < QUADS; ++q) {
        float x0 = float(rand() % (W - QUAD_PX)), y0 = float(rand() % (H - QUAD_PX));
        float x1 = x0 + QUAD_PX, y1 = y0 + QUAD_PX;
        auto X = [](float x) { return x / W * 2.f - 1.f; }; auto Y = [](float y) { return 1.f - y / H * 2.f; };
        float r = (rand() % 256) / 255.f, g = (rand() % 256) / 255.f, b = (rand() % 256) / 255.f;
        Vertex a = {X(x0), Y(y0), 0, 0, r, g, b, 1}, bq = {X(x1), Y(y0), 1, 0, r, g, b, 1}, c = {X(x0), Y(y1), 0, 1, r, g, b, 1}, d = {X(x1), Y(y1), 1, 1, r, g, b, 1};
        verts.insert(verts.end(), {a, bq, c, c, bq, d});
    }
    D3D11_BUFFER_DESC bd = {}; bd.ByteWidth = UINT(verts.size() * sizeof(Vertex)); bd.Usage = D3D11_USAGE_IMMUTABLE; bd.BindFlags = D3D11_BIND_VERTEX_BUFFER;
    D3D11_SUBRESOURCE_DATA sdata = {verts.data()}; ID3D11Buffer *vb = nullptr;
    if (FAILED(hr = dev->CreateBuffer(&bd, &sdata, &vb))) Fail(out, an, mn, "VertexBuffer", hr);

    std::vector<UINT> texels(256 * 256);
    for (UINT y = 0; y < 256; ++y) for (UINT x = 0; x < 256; ++x) texels[y * 256 + x] = ((x / 32 + y / 32) & 1) ? 0xffffffffu : 0xff808080u;
    D3D11_TEXTURE2D_DESC xd = {}; xd.Width = xd.Height = 256; xd.MipLevels = 1; xd.ArraySize = 1; xd.Format = DXGI_FORMAT_R8G8B8A8_UNORM;
    xd.SampleDesc.Count = 1; xd.Usage = D3D11_USAGE_IMMUTABLE; xd.BindFlags = D3D11_BIND_SHADER_RESOURCE;
    D3D11_SUBRESOURCE_DATA xdata = {texels.data(), 256 * 4}; ID3D11Texture2D *tex = nullptr; ID3D11ShaderResourceView *srv = nullptr;
    if (FAILED(hr = dev->CreateTexture2D(&xd, &xdata, &tex))) Fail(out, an, mn, "Texture", hr);
    if (FAILED(hr = dev->CreateShaderResourceView(tex, nullptr, &srv))) Fail(out, an, mn, "SRV", hr);
    D3D11_SAMPLER_DESC smp = {}; smp.Filter = D3D11_FILTER_MIN_MAG_MIP_LINEAR; smp.AddressU = smp.AddressV = smp.AddressW = D3D11_TEXTURE_ADDRESS_WRAP;
    smp.MaxLOD = D3D11_FLOAT32_MAX; ID3D11SamplerState *ss = nullptr;
    if (FAILED(hr = dev->CreateSamplerState(&smp, &ss))) Fail(out, an, mn, "Sampler", hr);
    D3D11_QUERY_DESC qd = {D3D11_QUERY_EVENT, 0}; ID3D11Query *done = nullptr;
    if (FAILED(hr = dev->CreateQuery(&qd, &done))) Fail(out, an, mn, "Query", hr);

    UINT stride = sizeof(Vertex), offset = 0; D3D11_VIEWPORT vp = {0, 0, float(W), float(H), 0, 1};
    LARGE_INTEGER f, t0, prev, now; QueryPerformanceFrequency(&f); QueryPerformanceCounter(&t0); prev = t0;
    double cpu0 = CpuSeconds(); std::vector<double> ms; UINT64 frames = 0; const float clear[4] = {0.1f, 0.1f, 0.2f, 1};
    for (;;) {
        MSG msg; while (PeekMessageW(&msg, nullptr, 0, 0, PM_REMOVE)) { TranslateMessage(&msg); DispatchMessageW(&msg); }
        ctx->OMSetRenderTargets(1, &rtv, nullptr); ctx->RSSetViewports(1, &vp); ctx->ClearRenderTargetView(rtv, clear);
        ctx->IASetInputLayout(il); ctx->IASetPrimitiveTopology(D3D11_PRIMITIVE_TOPOLOGY_TRIANGLELIST); ctx->IASetVertexBuffers(0, 1, &vb, &stride, &offset);
        ctx->VSSetShader(vs, nullptr, 0); ctx->PSSetShader(ps, nullptr, 0); ctx->PSSetShaderResources(0, 1, &srv); ctx->PSSetSamplers(0, 1, &ss);
        for (UINT dcall = 0; dcall < DRAWS; ++dcall) ctx->Draw(QUADS / DRAWS * 6, dcall * (QUADS / DRAWS * 6));
        if (onscreen) { hr = swap->Present(1, 0); if (FAILED(hr)) Fail(out, an, mn, "Present", hr); }
        else { ctx->End(done); ctx->Flush(); BOOL ok = FALSE; while (ctx->GetData(done, &ok, sizeof(ok), 0) == S_FALSE) SwitchToThread(); }
        HRESULT removed = dev->GetDeviceRemovedReason(); if (FAILED(removed)) Fail(out, an, mn, "DeviceRemoved", removed);
        ++frames; QueryPerformanceCounter(&now);
        ms.push_back((now.QuadPart - prev.QuadPart) * 1000.0 / f.QuadPart); prev = now;
        if ((now.QuadPart - t0.QuadPart) / double(f.QuadPart) >= seconds) break;
    }
    double elapsed = (now.QuadPart - t0.QuadPart) / double(f.QuadPart), cpu = CpuSeconds() - cpu0;
    std::vector<double> sorted = ms; std::sort(sorted.begin(), sorted.end());
    double p95 = sorted.empty() ? 0 : sorted[size_t(sorted.size() * 0.95) < sorted.size() ? size_t(sorted.size() * 0.95) : sorted.size() - 1];
    double fps = frames / elapsed, pixPerFrame = double(W) * H + double(QUADS) * QUAD_PX * QUAD_PX;
    fprintf(out, "%s,%s,%s,0x%x,%.1f,%llu,%.2f,%.2f,%.2f,%.0f,%.1f,%.2f,%.1f\n", an, mn, desc, unsigned(got), elapsed, (unsigned long long)frames, fps,
            1000.0 / fps, p95, fps * DRAWS, fps * pixPerFrame / 1e6, cpu, cpu / elapsed * 100.0);
    fclose(out);
    if (hwnd) DestroyWindow(hwnd);
    return 0;
}
