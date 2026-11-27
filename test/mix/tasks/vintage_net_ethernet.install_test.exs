# SPDX-FileCopyrightText: 2025 Jonatan Männchen
# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule Mix.Tasks.VintageNetEthernet.InstallTest do
  use ExUnit.Case, async: true

  import Igniter.Test

  @nerves_new_config """
  import Config

  # Configure the network using vintage_net
  #
  # Update regulatory_domain to your 2-letter country code E.g., "US"
  #
  # See https://github.com/nerves-networking/vintage_net for more information
  config :vintage_net,
    regulatory_domain: "00",
    config: [
      {"usb0", %{type: VintageNetDirect}},
      {"eth0",
       %{
         type: VintageNetEthernet,
         ipv4: %{method: :dhcp}
       }},
      {"wlan0", %{type: VintageNetWiFi}}
    ]
  """

  defp nerves_project(target_exs \\ "import Config\n") do
    test_project(files: %{"config/target.exs" => target_exs})
  end

  defp install(igniter, argv \\ []) do
    Igniter.compose_task(igniter, "vintage_net_ethernet.install", argv)
  end

  # Evaluate the generated config file and return the network interface
  # configurations the way that VintageNet gets them
  defp interface_configs(igniter, path \\ "config/target.exs") do
    content = igniter.rewrite |> Rewrite.source!(path) |> Rewrite.Source.get(:content)
    file = Path.join(System.tmp_dir!(), "vintage_net_ethernet_#{System.unique_integer()}.exs")

    try do
      File.write!(file, content)
      Config.Reader.read!(file)[:vintage_net][:config]
    after
      File.rm(file)
    end
  end

  test "adds eth0 with DHCP to config/target.exs in Nerves projects" do
    igniter =
      nerves_project()
      |> install()
      |> assert_has_patch("config/target.exs", """
      + |config :vintage_net, config: [{"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}]
      """)
      |> assert_unchanged("config/config.exs")

    assert igniter.notices == []
    assert igniter.warnings == []
    assert igniter.issues == []

    # This is the entry that `mix nerves.new` generates
    assert interface_configs(apply_igniter!(igniter)) ==
             [{"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}]
  end

  test "falls back to config/config.exs" do
    igniter =
      test_project()
      |> install()
      |> assert_creates("config/config.exs", """
      import Config
      config :vintage_net, config: [{"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}]
      """)
      |> refute_creates("config/target.exs")

    assert igniter.notices == []
  end

  test "is idempotent" do
    for argv <- [[], ["--ethernet-ifname", "end0"]],
        project <- [nerves_project(), test_project()] do
      project
      |> install(argv)
      |> apply_igniter!()
      |> install(argv)
      |> assert_unchanged()
    end
  end

  test "keeps the config from mix nerves.new" do
    igniter = nerves_project(@nerves_new_config) |> install() |> assert_unchanged()

    assert igniter.notices == []
    assert igniter.warnings == []
  end

  test "keeps a customized eth0" do
    igniter =
      nerves_project("""
      import Config

      config :vintage_net,
        regulatory_domain: "US",
        config: [
          {"eth0",
           %{
             type: VintageNetEthernet,
             mac_address: {MyMacAddressReader, :read, []},
             ipv4: %{method: :static, address: "10.0.0.2", prefix_length: 8}
           }}
        ]
      """)
      |> install()
      |> assert_unchanged()

    assert igniter.notices == []
  end

  test "keeps an eth0 that uses another technology" do
    nerves_project("""
    import Config

    config :vintage_net, config: [{"eth0", %{type: VintageNetBridge}}]
    """)
    |> install()
    |> assert_unchanged()
  end

  test "appends to the other network interfaces" do
    nerves_project("""
    import Config

    config :vintage_net,
      regulatory_domain: "SE",
      config: [
        {"usb0", %{type: VintageNetDirect}},
        {"wlan0", %{type: VintageNetWiFi}}
      ]
    """)
    |> install()
    |> assert_has_patch("config/target.exs", """
      |    {"usb0", %{type: VintageNetDirect}},
    - |    {"wlan0", %{type: VintageNetWiFi}}
    + |    {"wlan0", %{type: VintageNetWiFi}},
    + |    {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}
    """)
  end

  test "adds to the base config from vintage_net.install" do
    nerves_project("""
    import Config

    config :vintage_net, regulatory_domain: "US", config: []
    """)
    |> install()
    |> assert_has_patch("config/target.exs", """
    - |config :vintage_net, regulatory_domain: "US", config: []
    + |config :vintage_net,
    + |  regulatory_domain: "US",
    + |  config: [{"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}]
    """)
  end

  test "warns when the network interfaces aren't a list" do
    nerves_project("""
    import Config

    config :vintage_net, regulatory_domain: "US", config: MyApp.Network.interfaces()
    """)
    |> install()
    |> assert_unchanged()
    |> assert_has_warning(&(&1 =~ ~s|could not add "eth0"|))
  end

  describe "--ethernet-ifname" do
    test "sets the interface name" do
      nerves_project(@nerves_new_config)
      |> install(["--ethernet-ifname", "eth1"])
      |> assert_has_patch("config/target.exs", """
      - |    {"wlan0", %{type: VintageNetWiFi}}
      + |    {"wlan0", %{type: VintageNetWiFi}},
      + |    {"eth1", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}
      """)
    end

    test "rejects invalid interface names" do
      for bad <- ["", "eth 0", "eth/0", ~S(e"#{1}), "averyveryverylongname"] do
        nerves_project()
        |> install(["--ethernet-ifname", bad])
        |> assert_unchanged()
        |> assert_has_issue(&(&1 =~ "invalid --ethernet-ifname"))
      end
    end
  end
end
