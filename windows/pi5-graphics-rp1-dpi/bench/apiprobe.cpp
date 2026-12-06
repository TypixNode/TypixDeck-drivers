// SPDX-License-Identifier: BSD-2-Clause-Patent
// TypixDeck graphics API probe + Direct2D bench (run in the interactive session).
//   apiprobe.exe probe <result-file>
//   apiprobe.exe d2d hw|sw <seconds> <result-file>
// probe: one line per API (name,result,detail). d2d: one CSV line.
#define WIN32_LEAN_AND_MEAN
#define _CRT_SECURE_NO_WARNINGS
#include <windows.h>
#include <d3d11.h>
#include <d3d10_1.h>
#include <d3d9.h>
#include <d3d12.h>
#include <dxgi1_2.h>
#include <d2d1_1.h>
#include <dwrite.h>
#include <GL/gl.h>
#include <cstdio>
#include <cstdlib>
#include <vector>
#pragma comment(lib, "d3d11.lib")
#pragma comment(lib, "d3d10_1.lib")
#pragma comment(lib, "d3d9.lib")
#pragma comment(lib, "d3d12.lib")
#pragma comment(lib, "dxgi.lib")
#pragma comment(lib, "d2d1.lib")
#pragma comment(lib, "dwrite.lib")
#pragma comment(lib, "opengl32.lib")
#pragma comment(lib, "gdi32.lib")
#pragma comment(lib, "user32.lib")
#pragma comment(lib, "ole32.lib")

static FILE *out;
static void Line(const char *api, const char *result, const char *fmt, ...) {
    char detail[512]; va_list a; va_start(a, fmt); vsnprintf(detail, sizeof(detail), fmt, a); va_end(a);
    for (char *p = detail; *p; ++p) if (*p == ',' || *p == '\n') *p = ' ';
    fprintf(out, "%s,%s,%s\n", api, result, detail); fflush(out);
}
static void AdapterName(IUnknown *dev, char *name, size_t n) {
    strcpy(name, "?"); IDXGIDevice *dd = nullptr; IDXGIAdapter *ad = nullptr; DXGI_ADAPTER_DESC d = {};
    if (SUCCEEDED(dev->QueryInterface(__uuidof(IDXGIDevice), (void **)&dd)) && SUCCEEDED(dd->GetAdapter(&ad)) && SUCCEEDED(ad->GetDesc(&d)))
        WideCharToMultiByte(CP_UTF8, 0, d.Description, -1, name, int(n), nullptr, nullptr);
    if (ad) ad->Release(); if (dd) dd->Release();
}
static LRESULT CALLBACK WndProc(HWND h, UINT m, WPARAM w, LPARAM l) { return DefWindowProcW(h, m, w, l); }
static HWND MakeWindow() {
    WNDCLASSW wc = {}; wc.lpfnWndProc = WndProc; wc.hInstance = GetModuleHandleW(nullptr); wc.lpszClassName = L"TypixProbe"; wc.style = CS_OWNDC; RegisterClassW(&wc);
    return CreateWindowExW(0, wc.lpszClassName, L"probe", WS_OVERLAPPEDWINDOW, 0, 0, 320, 240, nullptr, nullptr, wc.hInstance, nullptr);
}

static void Probe() {
    char name[128];
    // D3D11 hardware at each feature level the runtime may ask for.
    { D3D_FEATURE_LEVEL want[] = {D3D_FEATURE_LEVEL_11_1, D3D_FEATURE_LEVEL_11_0, D3D_FEATURE_LEVEL_10_1, D3D_FEATURE_LEVEL_10_0, D3D_FEATURE_LEVEL_9_3}, got = {};
      ID3D11Device *d = nullptr; ID3D11DeviceContext *c = nullptr;
      HRESULT hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, want, 5, D3D11_SDK_VERSION, &d, &got, &c);
      if (SUCCEEDED(hr)) {
          AdapterName(d, name, sizeof(name));
          Line("D3D11 HW (ask 11_1..9_3)", "OK", "adapter=%s featurelevel=0x%x", name, unsigned(got));
          D3D11_FEATURE_DATA_D3D10_X_HARDWARE_OPTIONS o = {}; HRESULT h2 = d->CheckFeatureSupport(D3D11_FEATURE_D3D10_X_HARDWARE_OPTIONS, &o, sizeof(o));
          Line("Compute shader CS4.x", SUCCEEDED(h2) && o.ComputeShaders_Plus_RawAndStructuredBuffers_Via_Shader_4_x ? "YES" : "NO", "hr=0x%08lx flag=%d", (unsigned long)h2, int(o.ComputeShaders_Plus_RawAndStructuredBuffers_Via_Shader_4_x));
          D3D11_FEATURE_DATA_THREADING t = {}; d->CheckFeatureSupport(D3D11_FEATURE_THREADING, &t, sizeof(t));
          Line("D3D11 driver threading", "INFO", "concurrent_creates=%d command_lists=%d", int(t.DriverConcurrentCreates), int(t.DriverCommandLists));
          UINT fs = 0; d->CheckFormatSupport(DXGI_FORMAT_R16G16B16A16_FLOAT, &fs);
          Line("Format RGBA16F", fs & D3D11_FORMAT_SUPPORT_RENDER_TARGET ? "RT" : "no RT", "support=0x%x", fs);
          c->Release(); d->Release();
      } else Line("D3D11 HW (ask 11_1..9_3)", "FAIL", "hr=0x%08lx", (unsigned long)hr);
    }
    { D3D_FEATURE_LEVEL want[] = {D3D_FEATURE_LEVEL_11_0}, got = {}; ID3D11Device *d = nullptr;
      HRESULT hr = D3D11CreateDevice(nullptr, D3D_DRIVER_TYPE_HARDWARE, nullptr, 0, want, 1, D3D11_SDK_VERSION, &d, &got, nullptr);
      if (SUCCEEDED(hr)) { AdapterName(d, name, sizeof(name)); Line("D3D11 HW FL11_0 only", "OK", "adapter=%s", name); d->Release(); }
      else Line("D3D11 HW FL11_0 only", "FAIL", "hr=0x%08lx", (unsigned long)hr); }
    // D3D10.1 / D3D10.0
    { ID3D10Device1 *d = nullptr; HRESULT hr = D3D10CreateDevice1(nullptr, D3D10_DRIVER_TYPE_HARDWARE, nullptr, 0, D3D10_FEATURE_LEVEL_10_1, D3D10_1_SDK_VERSION, &d);
      if (SUCCEEDED(hr)) { AdapterName(d, name, sizeof(name)); Line("D3D10.1 HW FL10_1", "OK", "adapter=%s", name); d->Release(); }
      else Line("D3D10.1 HW FL10_1", "FAIL", "hr=0x%08lx", (unsigned long)hr); }
    { ID3D10Device1 *d = nullptr; HRESULT hr = D3D10CreateDevice1(nullptr, D3D10_DRIVER_TYPE_HARDWARE, nullptr, 0, D3D10_FEATURE_LEVEL_10_0, D3D10_1_SDK_VERSION, &d);
      if (SUCCEEDED(hr)) { AdapterName(d, name, sizeof(name)); Line("D3D10.1 API HW FL10_0", "OK", "adapter=%s", name); d->Release(); }
      else Line("D3D10.1 API HW FL10_0", "FAIL", "hr=0x%08lx", (unsigned long)hr); }
    // D3D9Ex HAL
    { HWND w = MakeWindow(); IDirect3D9Ex *d9 = nullptr; HRESULT hr = Direct3DCreate9Ex(D3D_SDK_VERSION, &d9);
      if (FAILED(hr)) Line("D3D9Ex create", "FAIL", "hr=0x%08lx", (unsigned long)hr);
      else {
          D3DADAPTER_IDENTIFIER9 id = {}; d9->GetAdapterIdentifier(0, 0, &id);
          D3DPRESENT_PARAMETERS pp = {}; pp.Windowed = TRUE; pp.SwapEffect = D3DSWAPEFFECT_DISCARD; pp.hDeviceWindow = w;
          IDirect3DDevice9Ex *dev = nullptr;
          hr = d9->CreateDeviceEx(0, D3DDEVTYPE_HAL, w, D3DCREATE_HARDWARE_VERTEXPROCESSING, &pp, nullptr, &dev);
          if (FAILED(hr)) { pp = {}; pp.Windowed = TRUE; pp.SwapEffect = D3DSWAPEFFECT_DISCARD; pp.hDeviceWindow = w;
              HRESULT h2 = d9->CreateDeviceEx(0, D3DDEVTYPE_HAL, w, D3DCREATE_SOFTWARE_VERTEXPROCESSING, &pp, nullptr, &dev);
              Line("D3D9Ex HAL device", SUCCEEDED(h2) ? "OK(swvp)" : "FAIL", "adapter0=%s hwvp=0x%08lx swvp=0x%08lx", id.Description, (unsigned long)hr, (unsigned long)h2); }
          else Line("D3D9Ex HAL device", "OK", "adapter0=%s", id.Description);
          if (dev) dev->Release(); d9->Release();
      }
      DestroyWindow(w); }
    // D3D12
    { ID3D12Device *d = nullptr; HRESULT hr = D3D12CreateDevice(nullptr, D3D_FEATURE_LEVEL_11_0, __uuidof(ID3D12Device), (void **)&d);
      Line("D3D12 FL11_0 default adapter", SUCCEEDED(hr) ? "OK" : "FAIL", "hr=0x%08lx", (unsigned long)hr); if (d) d->Release(); }
    // OpenGL
    { HWND w = MakeWindow(); HDC dc = GetDC(w); PIXELFORMATDESCRIPTOR pfd = {sizeof(pfd), 1, PFD_DRAW_TO_WINDOW | PFD_SUPPORT_OPENGL | PFD_DOUBLEBUFFER, PFD_TYPE_RGBA, 32};
      int pf = ChoosePixelFormat(dc, &pfd); SetPixelFormat(dc, pf, &pfd); HGLRC rc = wglCreateContext(dc);
      if (rc && wglMakeCurrent(dc, rc)) {
          Line("OpenGL (WGL)", "OK", "vendor=%s renderer=%s version=%s", (const char *)glGetString(GL_VENDOR), (const char *)glGetString(GL_RENDERER), (const char *)glGetString(GL_VERSION));
          wglMakeCurrent(nullptr, nullptr); wglDeleteContext(rc);
      } else Line("OpenGL (WGL)", "FAIL", "pf=%d err=%lu", pf, GetLastError());
      ReleaseDC(w, dc); DestroyWindow(w); }
    // Vulkan
    { HMODULE vk = LoadLibraryW(L"vulkan-1.dll");
      if (!vk) Line("Vulkan loader", "ABSENT", "vulkan-1.dll not found err=%lu", GetLastError());
      else {
          typedef int (__stdcall *PFN)(const void *, const void *, void **); typedef int (__stdcall *PFE)(void *, unsigned *, void **);
          auto create = (PFN)GetProcAddress(vk, "vkCreateInstance"); auto enumerate = (PFE)GetProcAddress(vk, "vkEnumeratePhysicalDevices");
          struct { int sType; const void *pNext; unsigned flags; const void *app; unsigned l; const void *ll; unsigned e; const void *ee; } ci = {1, nullptr, 0, nullptr, 0, nullptr, 0, nullptr};
          void *inst = nullptr; int r = create ? create(&ci, nullptr, &inst) : -999; unsigned n = 0;
          if (r == 0 && enumerate) enumerate(inst, &n, nullptr);
          Line("Vulkan", r == 0 && n ? "OK" : "NO DEVICE", "vkCreateInstance=%d physical_devices=%u", r, n);
      } }
}

// Direct2D bench: AA ellipses + text on a D3D11 (hw = V3D, sw = WARP) device,
// drawn into an off-screen DXGI surface; EndDraw + Flush + event wait per frame.
static void D2DBench(bool hw, double seconds) {
    const char *an = hw ? "d2d-hw" : "d2d-warp";
    D3D_FEATURE_LEVEL lv[] = {D3D_FEATURE_LEVEL_10_0}, got = {}; ID3D11Device *d = nullptr; ID3D11DeviceContext *c = nullptr;
    HRESULT hr = D3D11CreateDevice(nullptr, hw ? D3D_DRIVER_TYPE_HARDWARE : D3D_DRIVER_TYPE_WARP, nullptr, D3D11_CREATE_DEVICE_BGRA_SUPPORT, lv, 1, D3D11_SDK_VERSION, &d, &got, &c);
    if (FAILED(hr)) { Line(an, "FAIL", "D3D11CreateDevice BGRA hr=0x%08lx", (unsigned long)hr); return; }
    char name[128]; AdapterName(d, name, sizeof(name));
    ID2D1Factory1 *f = nullptr; D2D1CreateFactory(D2D1_FACTORY_TYPE_SINGLE_THREADED, __uuidof(ID2D1Factory1), nullptr, (void **)&f);
    IDXGIDevice *dd = nullptr; d->QueryInterface(__uuidof(IDXGIDevice), (void **)&dd);
    ID2D1Device *d2 = nullptr; hr = f->CreateDevice(dd, &d2); if (FAILED(hr)) { Line(an, "FAIL", "ID2D1Factory1::CreateDevice hr=0x%08lx", (unsigned long)hr); return; }
    ID2D1DeviceContext *dc = nullptr; d2->CreateDeviceContext(D2D1_DEVICE_CONTEXT_OPTIONS_NONE, &dc);
    D3D11_TEXTURE2D_DESC td = {}; td.Width = 1024; td.Height = 768; td.MipLevels = 1; td.ArraySize = 1; td.Format = DXGI_FORMAT_B8G8R8A8_UNORM; td.SampleDesc.Count = 1;
    td.BindFlags = D3D11_BIND_RENDER_TARGET | D3D11_BIND_SHADER_RESOURCE; ID3D11Texture2D *tex = nullptr; d->CreateTexture2D(&td, nullptr, &tex);
    IDXGISurface *surf = nullptr; tex->QueryInterface(__uuidof(IDXGISurface), (void **)&surf);
    D2D1_BITMAP_PROPERTIES1 bp = D2D1::BitmapProperties1(D2D1_BITMAP_OPTIONS_TARGET | D2D1_BITMAP_OPTIONS_CANNOT_DRAW, D2D1::PixelFormat(DXGI_FORMAT_B8G8R8A8_UNORM, D2D1_ALPHA_MODE_PREMULTIPLIED));
    ID2D1Bitmap1 *target = nullptr; hr = dc->CreateBitmapFromDxgiSurface(surf, &bp, &target); if (FAILED(hr)) { Line(an, "FAIL", "CreateBitmapFromDxgiSurface hr=0x%08lx", (unsigned long)hr); return; }
    dc->SetTarget(target); dc->SetAntialiasMode(D2D1_ANTIALIAS_MODE_PER_PRIMITIVE);
    ID2D1SolidColorBrush *br = nullptr; dc->CreateSolidColorBrush(D2D1::ColorF(0.2f, 0.6f, 1.f, 0.7f), &br);
    IDWriteFactory *wf = nullptr; DWriteCreateFactory(DWRITE_FACTORY_TYPE_SHARED, __uuidof(IDWriteFactory), (IUnknown **)&wf);
    IDWriteTextFormat *tf = nullptr; wf->CreateTextFormat(L"Segoe UI", nullptr, DWRITE_FONT_WEIGHT_NORMAL, DWRITE_FONT_STYLE_NORMAL, DWRITE_FONT_STRETCH_NORMAL, 18.f, L"en-us", &tf);
    D3D11_QUERY_DESC qd = {D3D11_QUERY_EVENT, 0}; ID3D11Query *q = nullptr; d->CreateQuery(&qd, &q);
    const int SHAPES = 2000, TEXTS = 100; srand(7);
    std::vector<D2D1_ELLIPSE> el(SHAPES); for (auto &e : el) e = D2D1::Ellipse(D2D1::Point2F(float(rand() % 1024), float(rand() % 768)), 6.f + rand() % 20, 6.f + rand() % 20);
    LARGE_INTEGER fq, t0, now = {}; QueryPerformanceFrequency(&fq); QueryPerformanceCounter(&t0);
    FILETIME a, b, k0, u0, k1, u1; GetProcessTimes(GetCurrentProcess(), &a, &b, &k0, &u0);
    unsigned frames = 0; HRESULT end = S_OK;
    for (;;) {
        dc->BeginDraw(); dc->Clear(D2D1::ColorF(0.05f, 0.05f, 0.1f));
        for (int i = 0; i < SHAPES; ++i) { if (i & 1) dc->FillEllipse(el[i], br); else dc->DrawEllipse(el[i], br, 2.f); }
        for (int i = 0; i < TEXTS; ++i) { wchar_t s[64]; int n = swprintf(s, 64, L"TypixDeck %d frame %u", i, frames);
            dc->DrawTextW(s, UINT32(n), tf, D2D1::RectF(float((i % 5) * 200), float((i / 5) * 38), float((i % 5) * 200 + 200), float((i / 5) * 38 + 38)), br); }
        end = dc->EndDraw(); if (FAILED(end)) break;
        c->End(q); c->Flush(); BOOL ok; while (c->GetData(q, &ok, sizeof(ok), 0) == S_FALSE) Sleep(0);
        ++frames; QueryPerformanceCounter(&now); if ((now.QuadPart - t0.QuadPart) / double(fq.QuadPart) >= seconds) break;
    }
    GetProcessTimes(GetCurrentProcess(), &a, &b, &k1, &u1);
    auto T = [](FILETIME x) { ULARGE_INTEGER v; v.LowPart = x.dwLowDateTime; v.HighPart = x.dwHighDateTime; return v.QuadPart / 1e7; };
    double el2 = (now.QuadPart - t0.QuadPart) / double(fq.QuadPart), cpu = T(k1) + T(u1) - T(k0) - T(u0);
    Line(an, FAILED(end) ? "FAIL" : "OK", "adapter=%s frames=%u seconds=%.1f fps=%.2f cpu_pct_one_core=%.1f enddraw=0x%08lx", name, frames, el2, frames / el2, cpu / el2 * 100, (unsigned long)end);
}

int wmain(int argc, wchar_t **argv) {
    if (argc < 3) return 2;
    if (_wcsicmp(argv[1], L"probe") == 0) { out = _wfopen(argv[2], L"a"); if (!out) return 3; CoInitialize(nullptr); Probe(); }
    else { if (argc < 5) return 2; out = _wfopen(argv[4], L"a"); if (!out) return 3; CoInitialize(nullptr); D2DBench(_wcsicmp(argv[2], L"hw") == 0, _wtof(argv[3])); }
    fclose(out); return 0;
}
