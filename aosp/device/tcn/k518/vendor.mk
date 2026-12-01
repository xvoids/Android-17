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
