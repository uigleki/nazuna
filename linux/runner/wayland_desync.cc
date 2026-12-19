// Flutter presents to a synchronized Wayland subsurface, whose buffers are only released when GTK commits the window.
// During a resize GTK waits for the renderer, which may itself be waiting for a buffer, and both hang forever.
// A desynchronized subsurface has its buffers released without GTK.
//
// The engine offers no access to the subsurface, but this definition of wl_proxy_marshal(), which it sends requests with, takes precedence over the one in libwayland-client.

#include <dlfcn.h>
#include <wayland-client.h>

#include <cstdarg>
#include <cstring>

namespace {

const struct wl_interface* interface_of(struct wl_proxy* proxy) {
  static auto get =
      reinterpret_cast<const struct wl_interface* (*)(struct wl_proxy*)>(
          dlsym(RTLD_DEFAULT, "wl_proxy_get_interface"));
  // Before Wayland 1.24, only the start of the object itself tells.
  return get != nullptr
             ? get(proxy)
             : *reinterpret_cast<const struct wl_interface**>(proxy);
}

}  // namespace

extern "C" __attribute__((visibility("default"))) void
wl_proxy_marshal(struct wl_proxy* proxy, uint32_t opcode, ...) {
  const struct wl_interface* interface = interface_of(proxy);
  if (opcode == WL_SUBSURFACE_SET_SYNC &&
      strcmp(interface->name, wl_subsurface_interface.name) == 0) {
    opcode = WL_SUBSURFACE_SET_DESYNC;
  }

  // The protocol allows at most 20 arguments
  union wl_argument arguments[20];
  int count = 0;
  va_list list;
  va_start(list, opcode);
  for (const char* type = interface->methods[opcode].signature; *type != '\0';
       type++) {
    switch (*type) {
      case 'i':
      case 'f':
      case 'h':
        arguments[count++].i = va_arg(list, int32_t);
        break;
      case 'u':
        arguments[count++].u = va_arg(list, uint32_t);
        break;
      case 's':
      case 'o':
      case 'n':
      case 'a':
        arguments[count++].s = static_cast<const char*>(va_arg(list, void*));
        break;
      default:
        // A version number or the mark of a nullable argument
        break;
    }
  }
  va_end(list);
  wl_proxy_marshal_array(proxy, opcode, arguments);
}
