cat > v.py <<"PYE"
"""Which Vulkan does the graphics card know? Games for Windows draw with it. Prints such as "1.3", or "none".
The tool "vulkaninfo" would say the same and a hundred pages more."""
import ctypes


def best():
    lib = ctypes.CDLL("libvulkan.so.1")
    # VkInstanceCreateInfo: its kind (1), and nothing asked for.
    info = (ctypes.c_uint64 * 8)(1, 0, 0, 0, 0, 0, 0, 0)
    instance = ctypes.c_void_p()
    if lib.vkCreateInstance(ctypes.byref(info), None, ctypes.byref(instance)):
        return None
    count = ctypes.c_uint32()
    lib.vkEnumeratePhysicalDevices(instance, ctypes.byref(count), None)
    cards = (ctypes.c_void_p * max(1, count.value))()
    lib.vkEnumeratePhysicalDevices(instance, ctypes.byref(count), cards)
    found = []
    for card in cards[: count.value]:
        # VkPhysicalDeviceProperties: version, driver, maker, card, kind, name (256), then 550 more bytes that nobody needs here.
        about = (ctypes.c_uint32 * 512)()
        lib.vkGetPhysicalDeviceProperties(ctypes.c_void_p(card), ctypes.byref(about))
        if about[4] != 4:  # 4: the processor draws, there is no card for it
            found.append((about[0] >> 22 & 0x7F, about[0] >> 12 & 0x3FF))
    return max(found, default=None)


try:
    version = best()
except (OSError, AttributeError):
    version = None
print(f"{version[0]}.{version[1]}" if version else "none")
PYE
time python3 -I v.py; sed -i "s/about\[4\] != 4/about[4] == 4/" v.py; python3 -I v.py; ls -la /usr/bin/ntfscp /usr/sbin/ntfscp /usr/bin/fuser 2>&1
