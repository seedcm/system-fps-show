# Build the OpenGL preload probe and the Vulkan implicit layer.
CC ?= cc
CFLAGS ?= -O2 -g -Wall -Wextra -Wno-cast-function-type -fPIC -fvisibility=hidden
BUILD ?= build
BUILD32 ?= build32

.PHONY: all 32 clean install

all: $(BUILD)/libfpsprobe_gl.so $(BUILD)/libfpsprobe_vk.so

32: $(BUILD32)/libfpsprobe_gl.so $(BUILD32)/libfpsprobe_vk.so

$(BUILD) $(BUILD32):
	mkdir -p $@

$(BUILD)/fpsprobe_core.o: fpsprobe_core.c fpsprobe_core.h | $(BUILD)
	$(CC) $(CFLAGS) -c fpsprobe_core.c -o $@

$(BUILD)/libfpsprobe_gl.so: fpsprobe_gl.c $(BUILD)/fpsprobe_core.o | $(BUILD)
	$(CC) $(CFLAGS) -shared -o $@ fpsprobe_gl.c $(BUILD)/fpsprobe_core.o -ldl

$(BUILD)/libfpsprobe_vk.so: fpsprobe_vk.c vk_min.h $(BUILD)/fpsprobe_core.o | $(BUILD)
	$(CC) $(CFLAGS) -shared -o $@ fpsprobe_vk.c $(BUILD)/fpsprobe_core.o

$(BUILD32)/fpsprobe_core.o: fpsprobe_core.c fpsprobe_core.h | $(BUILD32)
	$(CC) -m32 $(CFLAGS) -c fpsprobe_core.c -o $@

$(BUILD32)/libfpsprobe_gl.so: fpsprobe_gl.c $(BUILD32)/fpsprobe_core.o | $(BUILD32)
	$(CC) -m32 $(CFLAGS) -shared -o $@ fpsprobe_gl.c $(BUILD32)/fpsprobe_core.o -ldl

$(BUILD32)/libfpsprobe_vk.so: fpsprobe_vk.c vk_min.h $(BUILD32)/fpsprobe_core.o | $(BUILD32)
	$(CC) -m32 $(CFLAGS) -shared -o $@ fpsprobe_vk.c $(BUILD32)/fpsprobe_core.o

clean:
	rm -rf $(BUILD) $(BUILD32)
