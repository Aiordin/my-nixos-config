{ ... }:
{
  # ============================================================
  # 星露谷物语（Stardew Valley）多人联机
  #
  # 游戏监听 UDP 24642，局域网发现（Co-op → 加入局域网游戏）
  # 也走这个端口的广播。NixOS 防火墙默认拒绝一切入站，不放行时
  # 作为主机的一方不会出现在别人的服务器列表里，表现为「搜不到服务器」。
  # ============================================================
  networking.firewall.allowedUDPPorts = [
    24642
  ];

  # 如果还要用 Steam 好友邀请 / 远程同乐当主机，再补下面这行：
  # networking.firewall.allowedUDPPorts = [ 24642 27031 27032 27033 27034 27035 27036 3478 4379 4380 ];
  # networking.firewall.allowedTCPPorts = [ 27036 27037 ];

  # Open ports in the firewall.
  # networking.firewall.allowedTCPPorts = [ ... ];
  # Or disable the firewall altogether.
  # networking.firewall.enable = false;
}
