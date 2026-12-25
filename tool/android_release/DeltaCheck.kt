import com.example.flutter_base.ApkDelta
import java.io.File
fun main(args: Array<String>) {
    val (base, patch, out, target) = args.map(::File)
    ApkDelta.apply(base, patch, out, target.length()) { false }
    check(out.length() == target.length())
    check(runCatching { ApkDelta.apply(base, patch, out.resolveSibling("short"), 1) { false } }.isFailure)
    check(runCatching { ApkDelta.apply(base, patch, out.resolveSibling("cancel"), target.length()) { true } }.isFailure)
}
