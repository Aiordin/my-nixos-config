# fcitx5 补丁：候选窗高亮不跟随鼠标悬停
#
# 上游 InputWindow::hover() 在指针划过候选词时把 hoverIndex_ 设为该项，
# highlight() 又优先返回 hoverIndex_，于是鼠标悬停会覆盖键盘（数字键 / Tab）
# 选中的候选 —— 指针停在候选窗上时，键盘选词看起来像被"抢走"了。
#
# 补丁只删掉 hover() 里「按候选区域设置 hoverIndex_」这一段：
#   * 候选词的点击仍由 click() 按坐标独立判定，不受影响；
#   * 翻页按钮（上/下页）的悬停高亮保留。
#
# 版本耦合：补丁针对 fcitx5 5.1.23 的 src/ui/classic/inputwindow.cpp。
# 升级 fcitx5 后若 patch 应用失败，需要按新源码重新生成（见文件头部的 diff）。
final: prev: {
  fcitx5 = prev.fcitx5.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/fcitx5-no-hover-highlight.patch ];
  });
}
