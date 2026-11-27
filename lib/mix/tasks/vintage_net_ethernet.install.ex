# SPDX-FileCopyrightText: 2025 Jonatan Männchen
# SPDX-FileCopyrightText: 2026 Lars Wikman
#
# SPDX-License-Identifier: Apache-2.0
#
defmodule Mix.Tasks.VintageNetEthernet.Install.Docs do
  @moduledoc false

  @spec short_doc() :: String.t()
  def short_doc() do
    "Adds a wired Ethernet interface to your Nerves project's VintageNet configuration."
  end

  @spec example() :: String.t()
  def example() do
    "mix igniter.install vintage_net_ethernet"
  end

  @spec long_doc() :: String.t()
  def long_doc() do
    """
    #{short_doc()}

    This adds an Ethernet interface that gets its IP address using DHCP to the
    network interfaces in `config/target.exs`:

    ```elixir
    config :vintage_net,
      config: [
        {"eth0", %{type: VintageNetEthernet, ipv4: %{method: :dhcp}}}
      ]
    ```

    VintageNet's base configuration is added if the project doesn't have it. If
    the interface is already configured, it's left as it is. Other network
    interfaces aren't touched.

    If the project doesn't have a `config/target.exs`, the configuration is
    written to `config/config.exs`.

    ## Example

    ```bash
    #{example()}
    ```

    ## Options

    * `--ethernet-ifname` - The name of the Ethernet interface. Defaults to
      `eth0`.

    See the `VintageNetEthernet` documentation for everything else that can be
    configured, like setting the MAC address.
    """
  end
end

if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.VintageNetEthernet.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()}"

    @moduledoc __MODULE__.Docs.long_doc()

    use Igniter.Mix.Task

    alias VintageNet.Generator

    # Released versions of vintage_net don't have VintageNet.Generator yet
    @compile {:no_warn_undefined, Generator}

    @impl Igniter.Mix.Task
    def info(_argv, _composing_task) do
      %Igniter.Mix.Task.Info{
        group: :vintage_net_ethernet,
        example: __MODULE__.Docs.example(),
        schema: [ethernet_ifname: :string],
        defaults: [ethernet_ifname: "eth0"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      ifname = igniter.args.options[:ethernet_ifname]

      cond do
        not Code.ensure_loaded?(Generator) ->
          Igniter.add_issue(
            igniter,
            "vintage_net_ethernet: update vintage_net to a version that has VintageNet.Generator"
          )

        ifname =~ ~r/\A[A-Za-z0-9_.-]{1,15}\z/ ->
          Generator.add_interface(igniter, ifname, %{
            type: VintageNetEthernet,
            ipv4: %{method: :dhcp}
          })

        true ->
          Igniter.add_issue(
            igniter,
            "vintage_net_ethernet: invalid --ethernet-ifname #{inspect(ifname)}. Pass a name like eth0."
          )
      end
    end
  end
else
  defmodule Mix.Tasks.VintageNetEthernet.Install do
    @shortdoc "#{__MODULE__.Docs.short_doc()} | Install `igniter` to use"

    @moduledoc __MODULE__.Docs.long_doc()

    use Mix.Task

    @impl Mix.Task
    def run(_argv) do
      Mix.shell().error("""
      The task 'vintage_net_ethernet.install' requires igniter. Please install igniter and try again.

      For more information, see: https://igniter.hexdocs.pm/readme.html#installation
      """)

      exit({:shutdown, 1})
    end
  end
end
