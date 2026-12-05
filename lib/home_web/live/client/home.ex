defmodule HomeWeb.Client do
  use Phoenix.LiveView

  @spec mount(any(), any(), any()) :: {:ok, any()}
  def mount(_params, _session, socket) do
    {:ok, socket}
  end

  def render(assigns) do
    ~H"""
    <div>
      <h1>Client Home</h1>
      <p>Welcome to the client home page!</p>
    </div>
    """
  end
end
