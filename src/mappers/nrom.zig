const std = @import("std");
const Mapper = @import("./mapper.zig").Mapper;
const Cart = @import("../cart.zig").Cart;
const CPU = @import("../cpu.zig").CPU;
const PPU = @import("../ppu/ppu.zig").PPU;

// 1. CPU 访问卡带的 RAM 和 ROM 用到 Mapper。
// 2. PPU 访问卡带 PatternTable 和 NameTable 用到 Mapper。访问自己的内存也用到
/// The iNES format assigns mapper 0 to the NROM board,
/// which is the most common board type.
/// This was used by most early NES games.
pub const NROM = struct {
    const Self = @This();
    cart: *Cart,
    ppu: *PPU,
    mapper: Mapper,
    chr: []u8,

    const prg_ram = .{ .start = 0x6000, .end = 0x7FFF };
    const prg_rom_bank_1 = .{ .start = 0x8000, .end = 0xBFFF };
    const prg_rom_bank_2 = .{ .start = 0xC000, .end = 0xFFFF };

    /// Given a 16-bit address, return a pointer to the corresponding byte
    /// in cartridge memory.
    fn resolveAddr(self: *Self, addr: u16) *u8 {
        if (!(addr >= prg_ram.start and addr <= prg_rom_bank_2.end)) {
            std.debug.panic("Bad address to NROM: {x}", .{addr});
        }

        // PRG RAM
        if (addr < prg_rom_bank_1.start) {
            return &self.cart.prg_ram[addr - prg_ram.start];
        }

        // PRG ROM
        if (self.cart.header.prg_rom_banks == 1) {
            // If there is only 1 bank, it is mirrored into both banks 1 and two.
            // To avoid maintaining two identical memory regions,
            // I route all read/writes to the second bank into the first one.
            const resolved_addr = if (addr >= prg_rom_bank_2.start)
                addr - prg_rom_bank_2.start
            else
                addr - prg_rom_bank_1.start;

            return &self.cart.prg_rom[resolved_addr];
        }

        // No mirroring needed when there are 2 banks.
        return &self.cart.prg_rom[addr - prg_rom_bank_1.start];
    }

    /// Perform a read issued by the CPU
    fn nromRead(i_mapper: *Mapper, addr: u16) u8 {
        // @fieldParentPtr 这是一个内置函数，用于从结构体字段的指针获取外层结构体的指针
        // 返回值：包含该字段的外层结构体指针（这里是 *NROM）
        const self: *Self = @fieldParentPtr("mapper", i_mapper);
        const ptr = self.resolveAddr(addr);
        return ptr.*;
    }

    /// Perform a write issued by the CPU
    fn nromWrite(i_mapper: *Mapper, addr: u16, value: u8) void {
        const self: *Self = @fieldParentPtr("mapper", i_mapper);
        const ptr = self.resolveAddr(addr);
        ptr.* = value;
    }

    // Mapper：实际是卡带上的专用芯片（如 NROM 是直连线路，MMC1 是独立芯片）
    // CPU → 卡带Mapper → PPU
    //             ↘
    //             卡带ROM/RAM

    /// Read a byte from the cartridge's CHR ROM.
    fn ppuRead(i_mapper: *Mapper, addr: u16) u8 {
        const self: *Self = @fieldParentPtr("mapper", i_mapper);
        if (addr < 0x2000) return self.chr[addr];
        return self.ppu.readRAM(addr);
    }

    /// Write a byte to PPU memory.
    fn ppuWrite(i_mapper: *Mapper, addr: u16, value: u8) void {
        const self: *Self = @fieldParentPtr("mapper", i_mapper);
        if (addr < 0x2000) {
            if (self.cart.has_chr_ram) {
                self.cart.chr_ram[addr] = value;
            }

            // CHR ROM is read-only.
            return;
        }

        self.ppu.writeRAM(addr, value);
    }

    /// Create a new mapper that operates on `cart`.
    pub fn init(cart: *Cart, ppu: *PPU) Self {
        return .{
            .cart = cart,
            .ppu = ppu,
            // 把当前函数的地址传给mapper，mapper会调用当前结构体的函数
            .mapper = Mapper.init(nromRead, nromWrite, ppuRead, ppuWrite),
            // If the cart has CHR RAM, use it. Otherwise, use CHR ROM.
            .chr = if (cart.has_chr_ram) cart.chr_ram else cart.chr_rom,
        };
    }
};
