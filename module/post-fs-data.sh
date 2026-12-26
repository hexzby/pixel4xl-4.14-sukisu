#!/system/bin/sh
MODDIR="/data/adb/modules/coral_kernel_modules/vendor/lib/modules"

if [ -f "/vendor/lib/modules/modules.load" ]; then
    for m in $(cat /vendor/lib/modules/modules.load); do
        [ -f "$MODDIR/$m" ] && insmod "$MODDIR/$m" 2>/dev/null
    done
fi

for i in 1 2 3 4 5; do
    for m in "$MODDIR"/*.ko; do
        insmod "$m" 2>/dev/null
    done
done

echo 1 > /sys/kernel/boot_adsp/boot
