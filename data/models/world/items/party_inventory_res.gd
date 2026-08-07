class_name PartyInventoryResource
extends Resource
## Runtime container for the party's shared inventory and per-hero equipment.
##
## This resource is NOT authored as a .tres file -- it is populated at runtime
## by [InventoryService] from [code]data/models/world/items/player_inventory.json[/code]
## and persisted back via [method InventoryService.save].
##
## Layout
## - [member party_bag] -- shared consumables/unequipped items with quantity counts
## - [member equipment]  -- per-hero equipped items keyed by hero id String
##                          → Dictionary[ItemResource.EquipSlot (int), ItemResource]
##
## Neither field is @export: this is purely a runtime state container, analogous
## to how [TacticsPawnResource] holds AP/MP/turn state without @export.

## Shared consumable bag.  Key = ItemResource path (String), Value = quantity (int).
## Using resource path as key because [ItemResource] instances may not be stable
## across loads; the service resolves them to objects as needed.
var party_bag: Dictionary = {}   # { "res://...health_potion.tres": 3, ... }

## Per-hero equipment.  Key = hero id (String, e.g. "knight"),
## Value = Dictionary mapping EquipSlot (int) → ItemResource instance.
var equipment: Dictionary = {}   # { "knight": { 0: <ItemResource>, 1: <ItemResource> }, ... }
