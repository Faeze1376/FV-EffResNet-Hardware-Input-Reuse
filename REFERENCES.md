# References and their role

[1] Yusuf Suleiman Tahir and Bakhtiar Affendi Rosdi. FV-EffResNet: an efficient lightweight convolutional neural network for finger vein recognition. *PeerJ Computer Science*, 10:e1837, 2024. https://doi.org/10.7717/peerj-cs.1837

Role: source network architecture. The local compressed model comes from the [software study](https://github.com/Faeze1376/FV-EffResNet-Compression-Study), with its own protocols and numerical contract. These hardware repositories are not the original authors' code.

[2] AMD/Xilinx. *Floating-Point Operator v7.1 Product Guide*, PG060, December 16, 2020. https://docs.amd.com/v/u/en-US/pg060-floating-point

Role: vendor arithmetic primitives and their bit-accurate C-model interface. `scripts/create_floating_ips.tcl` explicitly selects IP v7.1 and the recorded latency/configuration. A newer PG060 landing page may describe v7.2; it must not be used to silently change this design's IP version.

[3] AMD/Xilinx. *Vivado Design Suite User Guide: Synthesis*, UG901, version 2022.2. https://docs.amd.com/r/2022.2-English/ug901-vivado-synthesis

Role: synthesis and VHDL flow, not an alternative CNN accelerator implementation.

[4] Duy Thanh Nguyen, Hyeonseung Je, Tuan Nghia Nguyen, Soojung Ryu, Kyujoong Lee, and Hyuk-Jae Lee. ShortcutFusion: From Tensorflow to FPGA-Based Accelerator With a Reuse-Aware Memory Allocation for Shortcut Data. *IEEE Transactions on Circuits and Systems I*, 2022. https://doi.org/10.1109/TCSI.2022.3153288 ; author preprint: https://arxiv.org/abs/2106.08167

Role: related work on reuse-aware shortcut memory allocation. It is not reimplemented here, and this repository does not make a matched quantitative speedup claim against ShortcutFusion.

[5] Alireza Khadem, Haojie Ye, and Trevor Mudge. CoDR: Computation and Data Reuse Aware CNN Accelerator. arXiv:2104.09798, 2021. https://arxiv.org/abs/2104.09798

Role: related work on computation/data reuse. Its weight sparsity/repetition/similarity mechanisms differ from caching the quantized input of compatible consumers. No CoDR implementation is supplied or used as the internal no-reuse baseline.

The local controlled comparison is the same handwritten engine with `ENABLE_REUSE` disabled/enabled. Cite published papers for their methods and the repository's archived reports for this implementation's measurements. Reuse as a general principle predates this study; these citations do not establish that the local mechanism is unprecedented.
