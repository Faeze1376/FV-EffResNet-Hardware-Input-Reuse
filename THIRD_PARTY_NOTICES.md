# Third-party notices

The controller, address logic, cache, integer datapath and interfaces are local handwritten VHDL. Network instruction/weight tables are model-specific generated data, not HLS-generated datapaths. References and their specific roles appear in `REFERENCES.md`.

AMD/Xilinx Floating-Point Operator IP and XPM blocks are vendor components. Recreate them in a properly installed Vivado environment under the applicable vendor terms; vendor generated IP sources, C-model binaries and bitstreams are not redistributed here. The simulation-only SystemVerilog/C++ DPI boundary does not belong to the synthesizable network core.

The PYNQ-Z2 XML board descriptions and image are preserved from the existing local project, retaining their embedded vendor notices. They describe the board and PS preset; they are not evidence of a physical board experiment. No blanket license is granted over the local research code by this private repository snapshot.
