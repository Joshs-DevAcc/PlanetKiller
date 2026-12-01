class_name Upgrades
extends RefCounted
## Everything the shop sells. Each list is a ladder of levels: level 0 is what
## you start with, and each later entry is one purchase. Edit costs and stats here.

## Any entry can also have "materials": {id: count}, taken from storage and backpack when bought.

## Mining tools. power = how fast it chews through material,
## hits_per_second = how often it strikes (pickaxe swings, or drill pulses).
const TOOLS := [
	{"name": "Rusty Pickaxe", "kind": "pickaxe", "power": 1.0, "hits_per_second": 2.0, "cost": 0,    "color": Color(0.55, 0.45, 0.38)},
	{"name": "Iron Pickaxe",  "kind": "pickaxe", "power": 1.7, "hits_per_second": 2.4, "cost": 80,   "color": Color(0.72, 0.72, 0.75)},
	{"name": "Steel Pickaxe", "kind": "pickaxe", "power": 2.8, "hits_per_second": 2.8, "cost": 350,  "color": Color(0.55, 0.65, 0.8)},
	{"name": "Hand Drill",    "kind": "drill",   "power": 4.5, "hits_per_second": 6.0, "cost": 1200, "materials": {Blocks.IRON_BAR: 4}, "color": Color(0.95, 0.75, 0.2)},
	{"name": "Power Drill",   "kind": "drill",   "power": 7.5, "hits_per_second": 8.0, "cost": 4000, "materials": {Blocks.IRON_BAR: 6, Blocks.GOLD_BAR: 3}, "color": Color(0.9, 0.3, 0.25)},
]

## How big a hole each strike takes out of the world, as a sphere radius in blocks.
const DIG_SIZE := [
	{"radius": 1.3, "cost": 0},
	{"radius": 1.7, "cost": 60},
	{"radius": 2.2, "cost": 250},
	{"radius": 2.8, "cost": 900},
	{"radius": 3.5, "cost": 3000},
]

const BACKPACK := [
	{"capacity": 40,  "cost": 0},
	{"capacity": 80,  "cost": 100},
	{"capacity": 160, "cost": 400},
	{"capacity": 320, "cost": 1500},
	{"capacity": 640, "cost": 5000},
]

## Weapons, fired with right click. damage per shot, shots_per_second, range in meters.
const WEAPONS := [
	{"name": "Pebble Blaster", "damage": 10.0, "shots_per_second": 3.0, "range": 18.0, "cost": 0,    "color": Color(0.6, 0.55, 0.5)},
	{"name": "Ion Blaster",    "damage": 22.0, "shots_per_second": 4.0, "range": 24.0, "cost": 300,  "color": Color(0.3, 0.8, 1.0)},
	{"name": "Plasma Rifle",   "damage": 45.0, "shots_per_second": 5.0, "range": 30.0, "cost": 1500, "color": Color(0.5, 1.0, 0.4)},
	{"name": "Arc Cannon",     "damage": 90.0, "shots_per_second": 6.0, "range": 36.0, "cost": 5000, "color": Color(1.0, 0.45, 0.9)},
]

## Armor raises your max health.
const ARMOR := [
	{"name": "Work Clothes",  "health": 100, "cost": 0},
	{"name": "Leather Vest",  "health": 150, "cost": 200},
	{"name": "Miner's Plate", "health": 225, "cost": 800},
	{"name": "Deep Suit",     "health": 350, "cost": 2500},
	{"name": "Core Armor",    "health": 500, "cost": 7000},
]

## Base upgrades. The refinery pays more for everything you sell.
const REFINERY := [
	{"name": "No Refinery",       "sell_bonus": 0.0,  "cost": 0},
	{"name": "Small Refinery",    "sell_bonus": 0.15, "cost": 500},
	{"name": "Refinery",          "sell_bonus": 0.35, "cost": 2000, "materials": {Blocks.STONE_BRICK: 20}},
	{"name": "Advanced Refinery", "sell_bonus": 0.6,  "cost": 6000, "materials": {Blocks.STONE_BRICK: 30, Blocks.IRON_BAR: 10}},
]

## The med bay speeds up healing, both at base and out in the field.
const MED_BAY := [
	{"name": "First Aid Kit", "regen": 4.0,  "base_heal": 30.0,  "cost": 0},
	{"name": "Med Bay",       "regen": 8.0,  "base_heal": 60.0,  "cost": 300},
	{"name": "Field Hospital", "regen": 14.0, "base_heal": 120.0, "cost": 1200},
]

## Jetpack. Jump, then hold Space in the air to fly. fuel = seconds of thrust when full,
## thrust = upward push in m/s² (gravity is 20, so anything above 20 climbs).
const JETPACK := [
	{"name": "No Jetpack",      "fuel": 0.0, "thrust": 0.0,  "cost": 0},
	{"name": "Rocket Pack",     "fuel": 1.2, "thrust": 34.0, "cost": 250,  "materials": {Blocks.IRON_BAR: 2}},
	{"name": "Jet Pack",        "fuel": 2.0, "thrust": 38.0, "cost": 700,  "materials": {Blocks.IRON_BAR: 4}},
	{"name": "Turbo Pack",      "fuel": 3.2, "thrust": 42.0, "cost": 2000, "materials": {Blocks.IRON_BAR: 6}},
	{"name": "Sky Pack",        "fuel": 5.0, "thrust": 48.0, "cost": 5500, "materials": {Blocks.GOLD_BAR: 4}},
]

## How fast the jetpack refills, in seconds of fuel per second (only while not thrusting).
const JET_RECHARGE := [
	{"name": "Slow Recharge",  "recharge": 0.25, "cost": 0},
	{"name": "Better Battery", "recharge": 0.4,  "cost": 300},
	{"name": "Power Cell",     "recharge": 0.65, "cost": 1000, "materials": {Blocks.IRON_BAR: 2}},
	{"name": "Fusion Cell",    "recharge": 1.0,  "cost": 3500, "materials": {Blocks.GOLD_BAR: 2}},
]

## The listening spike (press G while aiming at rock). Drives a spike into the wall and
## listens: it points at the nearest natural cave within range, and from Mk II also the
## richest ore nearby. cooldown = seconds between uses.
const SPIKES := [
	{"name": "No Listening Spike",   "range": 0.0,  "ore": false, "cooldown": 0.0, "cost": 0},
	{"name": "Listening Spike",      "range": 18.0, "ore": false, "cooldown": 8.0, "cost": 120},
	{"name": "Listening Spike Mk II","range": 24.0, "ore": true,  "cooldown": 6.0, "cost": 700,  "materials": {Blocks.IRON_BAR: 2}},
	{"name": "Deep Listener",        "range": 32.0, "ore": true,  "cooldown": 4.0, "cost": 2500, "materials": {Blocks.GOLD_BAR: 2}},
]

## The Seam Splitter (V while aiming at ore): one strike peels out a run of connected ore
## of the same kind, following the vein into the rock. cells = how many 0.5m grid
## points of ore it can follow (8 cells = 1 block), cooldown in seconds.
const SPLITTERS := [
	{"name": "No Seam Splitter",   "cells": 0,   "cooldown": 0.0, "cost": 0},
	{"name": "Seam Splitter",      "cells": 64,  "cooldown": 6.0, "cost": 350,  "materials": {Blocks.IRON: 6}},
	{"name": "Seam Splitter Mk II","cells": 200, "cooldown": 4.0, "cost": 1800, "materials": {Blocks.IRON_BAR: 3}},
	{"name": "Vein Ripper",        "cells": 520, "cooldown": 2.5, "cost": 6500, "materials": {Blocks.GOLD_BAR: 4}},
]

## The Hauler Bot: a little drone that follows you. When your backpack is full (or you
## press H) it takes the load, flies home along the path you walked, sells it, and
## comes back. capacity = how much it carries per trip, speed in m/s.
const HAULERS := [
	{"name": "No Hauler",        "capacity": 0,   "speed": 0.0,  "cost": 0},
	{"name": "Hauler Bot",       "capacity": 60,  "speed": 6.0,  "cost": 800,  "materials": {Blocks.IRON_BAR: 3}},
	{"name": "Hauler Bot Mk II", "capacity": 160, "speed": 9.0,  "cost": 3000, "materials": {Blocks.IRON_BAR: 6, Blocks.GOLD_BAR: 2}},
	{"name": "Hauler Bot Mk III","capacity": 400, "speed": 14.0, "cost": 9000, "materials": {Blocks.GOLD_BAR: 6}},
]

## The Drill Tank, a vehicle you drive (F to get in). Level 0 means you don't own one.
## bore = radius of the tunnel it cuts (m), power = drilling speed (like tool power),
## speed = driving speed (m/s), hopper = how much it carries, armor = share of monster
## damage it soaks up while you're inside.
const TANKS := [
	{"name": "No Drill Tank",    "bore": 0.0, "power": 0.0,  "speed": 0.0, "hopper": 0,    "armor": 0.0,  "cost": 0},
	{"name": "Drill Tank Mk I",  "bore": 1.8, "power": 3.0,  "speed": 5.0, "hopper": 200,  "armor": 0.6,  "cost": 1500,  "materials": {Blocks.IRON_BAR: 6}},
	{"name": "Drill Tank Mk II", "bore": 2.4, "power": 5.0,  "speed": 6.5, "hopper": 450,  "armor": 0.75, "cost": 5000,  "materials": {Blocks.IRON_BAR: 10, Blocks.GOLD_BAR: 4}},
	{"name": "Drill Tank Mk III","bore": 3.0, "power": 8.0,  "speed": 8.0, "hopper": 1000, "armor": 0.9,  "cost": 15000, "materials": {Blocks.GOLD_BAR: 10, Blocks.STONE_BRICK: 20}},
]

## How much mining progress one second of hitting gives, before power and hardness.
## A dig completes at 1.0. progress per hit = MINING_RATE * power / (hardness * hits_per_second)
const MINING_RATE := 1.3
