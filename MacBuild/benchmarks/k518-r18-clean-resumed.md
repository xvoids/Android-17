# K518 MNG r18 — clean native start and stage 7 recovery

The standalone script at 73d633c6d97d87292c32de0322b24bdba5314242 started in an empty directory on SMB-backed APFS on Apple Silicon. Diagnostic mode fetched k518-source-kit-c02-lzma and built the client installer without local reuse. The first six stages took 312, 3949, 644, 153, 2090 and 1479 seconds respectively.

Stage 7 stopped at 275 seconds because Bash could not create the here-string file. After remounting both private images, applied 222cf6a7a192918286c77d9a4a611021d4755f73 to the target launcher. Resumed from the generated graph in the workspace sandbox. Completed 3846 VNDK and 136987 platform actions, checked thin archives, packaged all images, copied the kit out and ran shasum -c SHA256SUMS and k518-restore --check on the copy. Both passed all 16 entries.

Diagnostic only. This run does not prove uninterrupted execution, automatic cleanup, strict SELinux validation or device boot.

~~~
SOURCE_INPUT_POLICY_KNOWN_EXCEPTIONS_CLEAR
Source VNDK 29 verified in raw system.img
system.img 973078528 / 973078528 bytes, Loader LBA [737280, 2637824), Linux LBA [745472, 2646016)
vendor1-prefix.img 234881024 / 234881024 bytes, Loader LBA [5554176, 6012928), Linux LBA [5562368, 6021120)
Protected Linux LBA ranges /data [2646016, 4939776), factory userdata [6041600, 30535680)
Verified MNG installer c16db4e2af34b27afdffe38fe3bea816c13ba2d2 4c996446cca37bd4174c1654f226015b00d838f471f86bd79c3bdf8f511b89d5
APEX activated: 44
COMPATIBLE
94dd3536624f0f2b822f2a28cf9137555adba274d66c31a120464213c428e75b  com.android.vndk.v29.apex
d07ad9e3f167dcd4f3fddd4bf68945f8b71cfc039ff601720f980e8cb5b9018b  images/boot.img
31364022c5c00f7930cdb01c10bdb19e6256b621ec46dff9fa5f6685da7d39e0  images/resource.img
119233c692c52b49fbd0ef6a2ada07ec084dda84207bf23780f08e2bd4ca0369  images/system.img
c0ffdb942cfed80c5df40cd130f0e9a15db84ac352730dbdd595cad0c8d4526a  images/vendor1-prefix.img
~~~
