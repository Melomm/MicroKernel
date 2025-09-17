@echo off
qemu-system-i386.exe -fda build\out\os.img -boot a -m 16
