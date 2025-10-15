defmodule StubsWeb.PageController do
  use StubsWeb, :controller

  def home(conn, _params) do
    render(conn, :home)
  end
end
