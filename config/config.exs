import Config

config :event_sursen,
  ecto_repos: [EventSursen.Repo]

config :event_sursen, EventSursen.Repo,
  database: "event_sursen_#{config_env()}",
  username: "postgres",
  password: "changeme",
  hostname: "localhost"
