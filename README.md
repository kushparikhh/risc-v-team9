# risc-v-team9


## HFT engine

### Memory-Mapped IO
- Each devie in a system is assingned a unique address range combining all system memory and peripherlas ito a singfle address space.
- Allows IO operations to be performed in the same way as regular memory accesses.
- Regions
  - Data input: Data is sent to device from external source
  - Data oiutpus: Device sends sata out to main memory or other components
  - Contol register: Let processor configure and control device
  - Status registers: Show what's currenbtly hapopening with device (e.g. use of a busy bit to see if device is still processing data)