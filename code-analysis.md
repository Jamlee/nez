# 代码剖析

《从零开始编写NES模拟器教程》第3课、用代码实现总线、内存、ROM、Mapper - 肥佬伊士活的文章 - 知乎
https://zhuanlan.zhihu.com/p/682511343

《从零开始编写NES模拟器教程》第4课、PPU背景绘制 - 肥佬伊士活的文章 - 知乎
https://zhuanlan.zhihu.com/p/4611366898

## CPU

### 6502 架构，软件区分不同IRQ源

在IRQ处理程序中：
- 依次检查各个设备的状态寄存器
- 通过特定标志位判断中断源

### 时钟驱动CPU入口

```zig
pub inline fn tick(self: *Self) !void {
    try self.cpu.tick();
    self.apu.tickByCpuClock();

    self.apu_sample_clock += 44100;
    if (self.apu_sample_clock >= 1789773) {
        self.apu_sample_clock -= 1789773;
        try self.audio_sample_queue.push(self.apu.out_volume);
    }

    // one CPU tick is 3 PPU ticks
    self.ppu.tick();
    self.ppu.tick();
    self.ppu.tick();
}
```

## PPU

### 界面的大小

32 * 30 个瓦片。32表示水平方向（列数），30表示垂直方向（行数）
256 * 240 个像素

### 计算 pattern table 的大小，它用于存储精灵和背景的图像数据

- 16 * 16 * 8 * 2 = 4096。 16 * 16 个瓦片，每个瓦片 8 * 8 个像素，每个像素 2 个bit
- 128 * 128 = 16384。16 * 16 个瓦片，每个瓦片 8 * 8 个像素，这就是总像素

```zig
pub const pattern_table_size: u16 = 16 * 16 * 8 * 2; // 0x1000
pub const pattern_table_size_px: u16 = 128 * 128;
```

### OAM 使用寄存器访问

在NES架构中，$2003是PPU的寄存器地址：

寄存器映射：
$2003：OAM地址寄存器（oam_addr）
$2004：OAM数据寄存器（oam_data）
$4014：OAM DMA寄存器（oam_dma）

硬件实现：
这些地址属于CPU的I/O地址空间
不是内存地址，而是特殊功能寄存器
通过写入/读取这些地址来访问OAM

### OAM 精灵大小

- 256个精灵，每个精灵4个字节

OAM 全名叫做 Primary OAM Memory，还有 Secondary OAM Memory，实际上就是 Primary OAM Memory 的一个缓存，其大小支持 8 个精灵信息。前面我们说过，一帧画面有 240 条可见的 Scanline，这 Secondary OAM Memory 就是用来存放当前 Scanline 将要渲染的精灵信息。所以说一条 Scanline 上最多只有 8 个精灵。


## raylib

### 音频

frames 表示请求音频帧的数量，buffer_ 是一个指向缓存区的指针。

```zig
fn rlAudioInputCallback(buffer_: ?*anyopaque, frames: c_uint) callconv(.C) void {
    ...
}
```

