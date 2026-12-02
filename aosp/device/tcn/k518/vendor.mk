# Board-specific modules built for the K518 vendor partition.
PRODUCT_PACKAGES += \
    K518Defaults \
    K518Settings \
    K518StatusBar \
    k518-display \
    k518-thermal-service \
    android.hardware.graphics.allocator@2.0-service \
    android.hardware.graphics.composer@2.1-service \
    android.hardware.media.omx@1.0-service

PRODUCT_COPY_FILES += \
    device/tcn/k518/vendor/k518-power.sh:$(TARGET_COPY_OUT_VENDOR)/etc/k518-power.sh

PRODUCT_PACKAGES += k518-libGLES_mali k518-gralloc.rk30board k518-hwcomposer.rk30board k518-libdrm_rockchip k518-libgralloc_drm k518-librga k518-libsync_vendor

PRODUCT_PACKAGES += K518OwnerDisplay


# This source is staged from the Tablet Client repository for an API37 image.
ifneq ($(wildcard device/tcn/k518/tablet-client-native/Android.bp),)
PRODUCT_PACKAGES += libqw1_tablet_capture_surface_api37 qw1-tablet-boot qw1-tablet-setup
$(call soong_config_set_bool,k518,tablet_client_api37,true)
endif
