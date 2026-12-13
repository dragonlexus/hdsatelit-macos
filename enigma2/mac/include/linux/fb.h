/* HD Satelit pentru macOS (MAC1312A): framebufferul Linux nu exista; desenul merge prin SDL2 (lib/gdi/sdl.cpp).
 * Numai structurile, ca lib/gdi/fb.cpp sa se compileze (nu se foloseste pe Mac). */
#ifndef HDS_MAC_FB_H
#define HDS_MAC_FB_H
#include <linux/types.h>
struct fb_bitfield { __u32 offset, length, msb_right; };
struct fb_var_screeninfo { __u32 xres, yres, xres_virtual, yres_virtual, xoffset, yoffset, bits_per_pixel, grayscale; struct fb_bitfield red, green, blue, transp; __u32 nonstd, activate, height, width, accel_flags, pixclock, left_margin, right_margin, upper_margin, lower_margin, hsync_len, vsync_len, sync, vmode, rotate, colorspace, reserved[4]; };
struct fb_fix_screeninfo { char id[16]; unsigned long smem_start; __u32 smem_len, type, type_aux, visual; __u16 xpanstep, ypanstep, ywrapstep; __u32 line_length; unsigned long mmio_start; __u32 mmio_len, accel; __u16 capabilities, reserved[2]; };
struct fb_cmap { __u32 start, len; __u16 *red, *green, *blue, *transp; };
#define FBIOGET_VSCREENINFO 0x4600
#define FBIOPUT_VSCREENINFO 0x4601
#define FBIOGET_FSCREENINFO 0x4602
#define FBIOPUTCMAP 0x4605
#define FBIOPAN_DISPLAY 0x4606
#define FBIO_WAITFORVSYNC 0x40044620
#define FB_ACTIVATE_NOW 0
#define FB_ACTIVATE_ALL 64
#define FB_VISUAL_TRUECOLOR 2
#endif
