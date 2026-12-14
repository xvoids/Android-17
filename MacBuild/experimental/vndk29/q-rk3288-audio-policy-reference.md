# K518 r18 audio policy reference

All seven XML files below parsed successfully, and xmllint resolved the five includes in the top-level policy. The primary module attaches Speaker, Built-In Mic and HDMIIn, selects Speaker by default, and has direct IEC61937 profiles. Include this topology, the volume curves and effects in a source release after verifying provenance and current audio schema compatibility.

~~~text

e20164e2412fa4b6497a908b2304dd8fe19684925fbae38ed6461ad60f3a9ec2  ./a2dp_audio_policy_configuration.xml
61c6fe7cdd977c32b0014bdf1b07277b1cb7bebe1369b8907660fdee72d639a3  ./audio_effects.xml
e0a97b510ac15915c6b866ea1c32e5b22e115138e09055575a9200500bcf939e  ./audio_policy_configuration.xml
a70518efb5817da5937e779f4cd27b1b604f5e5e316adb02cf970567a432171a  ./audio_policy_volumes_drc.xml
700b3e3979801bc09875e948bfae489d4c488e8b17911e8dcc2eebbfd17bb4ec  ./default_volume_tables.xml
44aa04e6a3fe674bf22e1e87fee602ca4d42e701740bf96f0101fe6c3b2abe09  ./r_submix_audio_policy_configuration.xml
13f6bfaa10b9e77974b0e250fb59e4f583ce0a623766c8cfce1451c96f37afde  ./usb_audio_policy_configuration.xml
~~~
