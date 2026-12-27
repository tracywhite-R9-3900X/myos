// Draws the way a Windows game does, and reads the result back. A window alone does not prove that games can draw.
// It fills a picture with one color through DirectX 11, then does the same with DirectX 12, and writes what
// happened to the file given as its first argument.
#define COBJMACROS
#define WIDL_C_INLINE_WRAPPERS
#define INITGUID
#include <initguid.h>
#include <d3d11.h>
#include <d3d12.h>
#include <dxgi1_4.h>
#include <stdio.h>

static const float color[4] = {1.0f, 0.0f, 1.0f, 1.0f}; // pink, which nothing shows by accident
#define PINK 0xffff00ffu
#define SIZE 64

static HRESULT dx11(FILE *out) {
    ID3D11Device *device; ID3D11DeviceContext *context; D3D_FEATURE_LEVEL level;
    HRESULT hr = D3D11CreateDevice(NULL, D3D_DRIVER_TYPE_HARDWARE, NULL, 0, NULL, 0, D3D11_SDK_VERSION, &device, &level, &context);
    if (FAILED(hr)) return hr;
    IDXGIDevice *dxgi; IDXGIAdapter *adapter; DXGI_ADAPTER_DESC about;
    if (SUCCEEDED(ID3D11Device_QueryInterface(device, &IID_IDXGIDevice, (void **)&dxgi)) &&
        SUCCEEDED(IDXGIDevice_GetAdapter(dxgi, &adapter)) && SUCCEEDED(IDXGIAdapter_GetDesc(adapter, &about)))
        fprintf(out, "card=%ls\n", about.Description);
    fprintf(out, "dx11_level=%x\n", level);

    D3D11_TEXTURE2D_DESC want = {SIZE, SIZE, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0}, D3D11_USAGE_DEFAULT, D3D11_BIND_RENDER_TARGET, 0, 0};
    ID3D11Texture2D *picture, *copy; ID3D11RenderTargetView *view; D3D11_MAPPED_SUBRESOURCE pixels;
    if (FAILED(hr = ID3D11Device_CreateTexture2D(device, &want, NULL, &picture))) return hr;
    if (FAILED(hr = ID3D11Device_CreateRenderTargetView(device, (ID3D11Resource *)picture, NULL, &view))) return hr;
    want.Usage = D3D11_USAGE_STAGING; want.BindFlags = 0; want.CPUAccessFlags = D3D11_CPU_ACCESS_READ;
    if (FAILED(hr = ID3D11Device_CreateTexture2D(device, &want, NULL, &copy))) return hr;
    ID3D11DeviceContext_ClearRenderTargetView(context, view, color);
    ID3D11DeviceContext_CopyResource(context, (ID3D11Resource *)copy, (ID3D11Resource *)picture);
    if (FAILED(hr = ID3D11DeviceContext_Map(context, (ID3D11Resource *)copy, 0, D3D11_MAP_READ, 0, &pixels))) return hr;
    return ((UINT *)((char *)pixels.pData + pixels.RowPitch * (SIZE / 2)))[SIZE / 2] == PINK ? S_OK : S_FALSE;
}

static HRESULT dx12(void) {
    HMODULE lib = LoadLibraryA("d3d12.dll");
    PFN_D3D12_CREATE_DEVICE create = lib ? (PFN_D3D12_CREATE_DEVICE)(void *)GetProcAddress(lib, "D3D12CreateDevice") : NULL;
    if (!create) return E_NOTIMPL;
    ID3D12Device *device; ID3D12CommandQueue *queue; ID3D12CommandAllocator *memory; ID3D12GraphicsCommandList *list;
    ID3D12DescriptorHeap *heap; ID3D12Resource *picture, *copy; ID3D12Fence *fence; HRESULT hr;
    if (FAILED(hr = create(NULL, D3D_FEATURE_LEVEL_11_0, &IID_ID3D12Device, (void **)&device))) return hr;
    D3D12_COMMAND_QUEUE_DESC queue_desc = {0};
    if (FAILED(hr = ID3D12Device_CreateCommandQueue(device, &queue_desc, &IID_ID3D12CommandQueue, (void **)&queue))) return hr;
    if (FAILED(hr = ID3D12Device_CreateCommandAllocator(device, 0, &IID_ID3D12CommandAllocator, (void **)&memory))) return hr;
    if (FAILED(hr = ID3D12Device_CreateCommandList(device, 0, 0, memory, NULL, &IID_ID3D12GraphicsCommandList, (void **)&list))) return hr;
    D3D12_DESCRIPTOR_HEAP_DESC heap_desc = {D3D12_DESCRIPTOR_HEAP_TYPE_RTV, 1, 0, 0};
    if (FAILED(hr = ID3D12Device_CreateDescriptorHeap(device, &heap_desc, &IID_ID3D12DescriptorHeap, (void **)&heap))) return hr;

    D3D12_HEAP_PROPERTIES on_card = {D3D12_HEAP_TYPE_DEFAULT, 0, 0, 1, 1}, readable = {D3D12_HEAP_TYPE_READBACK, 0, 0, 1, 1};
    D3D12_RESOURCE_DESC want = {D3D12_RESOURCE_DIMENSION_TEXTURE2D, 0, SIZE, SIZE, 1, 1, DXGI_FORMAT_R8G8B8A8_UNORM, {1, 0},
        D3D12_TEXTURE_LAYOUT_UNKNOWN, D3D12_RESOURCE_FLAG_ALLOW_RENDER_TARGET};
    if (FAILED(hr = ID3D12Device_CreateCommittedResource(device, &on_card, 0, &want, D3D12_RESOURCE_STATE_RENDER_TARGET, NULL,
        &IID_ID3D12Resource, (void **)&picture))) return hr;
    D3D12_RESOURCE_DESC room = {D3D12_RESOURCE_DIMENSION_BUFFER, 0, 256 * SIZE, 1, 1, 1, DXGI_FORMAT_UNKNOWN, {1, 0},
        D3D12_TEXTURE_LAYOUT_ROW_MAJOR, 0};
    if (FAILED(hr = ID3D12Device_CreateCommittedResource(device, &readable, 0, &room, D3D12_RESOURCE_STATE_COPY_DEST, NULL,
        &IID_ID3D12Resource, (void **)&copy))) return hr;
    D3D12_CPU_DESCRIPTOR_HANDLE view = ID3D12DescriptorHeap_GetCPUDescriptorHandleForHeapStart(heap);
    ID3D12Device_CreateRenderTargetView(device, picture, NULL, view);
    ID3D12GraphicsCommandList_ClearRenderTargetView(list, view, color, 0, NULL);
    D3D12_RESOURCE_BARRIER change = {.Type = D3D12_RESOURCE_BARRIER_TYPE_TRANSITION, .Transition = {picture, 0,
        D3D12_RESOURCE_STATE_RENDER_TARGET, D3D12_RESOURCE_STATE_COPY_SOURCE}};
    ID3D12GraphicsCommandList_ResourceBarrier(list, 1, &change);
    D3D12_TEXTURE_COPY_LOCATION from = {.pResource = picture, .Type = D3D12_TEXTURE_COPY_TYPE_SUBRESOURCE_INDEX};
    D3D12_TEXTURE_COPY_LOCATION to = {.pResource = copy, .Type = D3D12_TEXTURE_COPY_TYPE_PLACED_FOOTPRINT,
        .PlacedFootprint = {0, {DXGI_FORMAT_R8G8B8A8_UNORM, SIZE, SIZE, 1, 256}}};
    ID3D12GraphicsCommandList_CopyTextureRegion(list, &to, 0, 0, 0, &from, NULL);
    if (FAILED(hr = ID3D12GraphicsCommandList_Close(list))) return hr;
    ID3D12CommandQueue_ExecuteCommandLists(queue, 1, (ID3D12CommandList **)&list);
    if (FAILED(hr = ID3D12Device_CreateFence(device, 0, 0, &IID_ID3D12Fence, (void **)&fence))) return hr;
    ID3D12CommandQueue_Signal(queue, fence, 1);
    for (int i = 0; i < 600 && ID3D12Fence_GetCompletedValue(fence) < 1; i++) Sleep(50);
    char *pixels;
    if (FAILED(hr = ID3D12Resource_Map(copy, 0, NULL, (void **)&pixels))) return hr;
    return ((UINT *)(pixels + 256 * (SIZE / 2)))[SIZE / 2] == PINK ? S_OK : S_FALSE;
}

static void result(FILE *out, const char *name, HRESULT hr) {
    if (hr == S_OK) fprintf(out, "%s=drawn\n", name);
    else if (hr == S_FALSE) fprintf(out, "%s=wrong color\n", name);
    else fprintf(out, "%s=error %08lx\n", name, (unsigned long)hr);
    fflush(out); // in case the next one crashes
}

int main(int count, char **words) {
    FILE *out = fopen(count > 1 ? words[1] : "draw3d.txt", "wb");
    if (!out) return 1;
    result(out, "dx11", dx11(out));
    result(out, "dx12", dx12());
    fprintf(out, "end\n");
    return fclose(out);
}
