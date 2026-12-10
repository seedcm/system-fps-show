# Build the OpenGL preload probe and the Vulkan layer.
CC ?= cc
CFLAGS ?= -O2 -g -Wall -Wextra -Wno-cast-function-type -fPIC -fvisibility=hidden
BUILD ?= build
BUILD32 ?= build32

.PHONY: all 32 clean install

all: $(BUILD)/libsysteminfoprobe_gl.so $(BUILD)/libsysteminfoprobe_vk.so

32: $(BUILD32)/libsysteminfoprobe_gl.so $(BUILD32)/libsysteminfoprobe_vk.so

$(BUILD) $(BUILD32):
	mkdir -p $@

$(BUILD)/systeminfoprobe_core.o: systeminfoprobe_core.c systeminfoprobe_core.h | $(BUILD)
	$(CC) $(CFLAGS) -c systeminfoprobe_core.c -o $@

$(BUILD)/libsysteminfoprobe_gl.so: systeminfoprobe_gl.c $(BUILD)/systeminfoprobe_core.o | $(BUILD)
	$(CC) $(CFLAGS) -shared -o $@ systeminfoprobe_gl.c $(BUILD)/systeminfoprobe_core.o -ldl

$(BUILD)/libsysteminfoprobe_vk.so: systeminfoprobe_vk.c vk_min.h $(BUILD)/systeminfoprobe_core.o | $(BUILD)
	$(CC) $(CFLAGS) -shared -o $@ systeminfoprobe_vk.c $(BUILD)/systeminfoprobe_core.o

$(BUILD32)/systeminfoprobe_core.o: systeminfoprobe_core.c systeminfoprobe_core.h | $(BUILD32)
	$(CC) -m32 $(CFLAGS) -c systeminfoprobe_core.c -o $@

$(BUILD32)/libsysteminfoprobe_gl.so: systeminfoprobe_gl.c $(BUILD32)/systeminfoprobe_core.o | $(BUILD32)
	$(CC) -m32 $(CFLAGS) -shared -o $@ systeminfoprobe_gl.c $(BUILD32)/systeminfoprobe_core.o -ldl

$(BUILD32)/libsysteminfoprobe_vk.so: systeminfoprobe_vk.c vk_min.h $(BUILD32)/systeminfoprobe_core.o | $(BUILD32)
	$(CC) -m32 $(CFLAGS) -shared -o $@ systeminfoprobe_vk.c $(BUILD32)/systeminfoprobe_core.o

clean:
	rm -rf $(BUILD) $(BUILD32)
