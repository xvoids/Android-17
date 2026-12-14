# C11 APEX activation on the K518 image pair

Compared the C11 and Python reference paths with the K518 5.10.275 kernel configuration, rebuilt EROFS system, and extracted MNG r18 reference vendor. Both activated 44 APEX packages and exited with COMPATIBLE. This proves agreement for this image pair. A vendor built entirely from the approved source inputs remains to be verified.

system.img 973078528 / 973078528 bytes, Loader LBA [737280, 2637824), Linux LBA [745472, 2646016)
vendor1-prefix.img 234881024 / 234881024 bytes, Loader LBA [5554176, 6012928), Linux LBA [5562368, 6021120)
Protected Linux LBA ranges /data [2646016, 4939776), factory userdata [6041600, 30535680)
APEX activated: 44
COMPATIBLE
4bec4374f97376f382871d720ef44666d3556f9e9e7fb6a1a27bf5dd1fe23a2d  system-native-vndk-matrix.erofs.img
a0e465dbbfff2d1c61b49e0367ec29e9bc913e63a5e68a555b6260042cb71e9c  vendor-clean.img
