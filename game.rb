# frozen_string_literal: true

GAME = {
  id: "dungeon_loop",
  name: "Dungeon Loop",
  window_title: "Dungeon Loop",
  bundle_id: "com.pusewicz.dungeon-loop",
  version: "0.1.0"
}.freeze

REFERENCE_SCENES = {
  "play" => %w[-seed:7 -from:8],
  "menu" => %w[-seed:7 -paused]
}.freeze

SPEED_LIMITS = { "rules" => 5.0, "frame" => 12.0 }.freeze
