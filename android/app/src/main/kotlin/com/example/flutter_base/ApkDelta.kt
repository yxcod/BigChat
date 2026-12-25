package com.example.flutter_base

import java.io.*
import java.util.zip.GZIPInputStream

// QX01: big endian (source offset or -1 for literal, length), then literal bytes.
object ApkDelta {
    fun apply(base: File, patch: File, target: File, size: Long, cancelled: () -> Boolean) {
        require(size in 1..2147483647L)
        RandomAccessFile(base, "r").use { old ->
            DataInputStream(GZIPInputStream(patch.inputStream().buffered(), 65536).buffered()).use { input ->
                require(input.readInt() == 0x51583031)
                target.outputStream().buffered().use { out ->
                    val buf = ByteArray(65536)
                    var remaining = size
                    var commands = 0
                    while (remaining > 0) {
                        require(++commands <= 200000)
                        val offset = input.readInt()
                        var length = input.readInt()
                        require(length > 0 && length <= remaining)
                        if (offset != -1) {
                            require(offset >= 0 && offset.toLong() + length <= old.length())
                            old.seek(offset.toLong())
                        }
                        remaining -= length
                        while (length > 0) {
                            check(!cancelled())
                            val n = minOf(length, buf.size)
                            if (offset == -1) input.readFully(buf, 0, n) else old.readFully(buf, 0, n)
                            out.write(buf, 0, n)
                            length -= n
                        }
                    }
                    require(input.read() == -1)
                }
            }
        }
    }
}
