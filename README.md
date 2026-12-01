<h1 align="center">
  <img src="snap/gui/flightgear.svg" alt="FlightGear" width="128">
  <br />
  FlightGear
</h1>

<p align="center"><b>This is the snap for FlightGear</b>, <i>"a free, open source flight simulator"</i>. It works on Ubuntu, Fedora, Debian, and other major Linux distributions.</p>

<p align="center">
<a href="https://snapcraft.io/flightgear"><img src="https://snapcraft.io/flightgear/badge.svg" alt="Snap Status"></a>
</p>

<p align="center">Published for <img src="https://raw.githubusercontent.com/anythingcodes/slack-emoji-for-techies/gh-pages/emoji/tux.png" align="top" width="24" /> with 💝 by Snapcrafters</p>

## Install

    sudo snap install flightgear

([Don't have snapd installed?](https://snapcraft.io/docs/core/install))

[![Get it from the Snap Store](https://snapcraft.io/static/images/badges/en/snap-store-white.svg)](https://snapcraft.io/flightgear)

The FlightGear data files (fgdata) ship inside the snap, so there is nothing
else to download before the first flight.

## Where your files go

FlightGear keeps settings, downloaded aircraft and TerraSync scenery in

    ~/snap/flightgear/common/.fgfs

This folder is kept as is when the snap refreshes. If you used an older
version of the snap, the first launch moves your old `.fgfs` folder there.

Older versions also asked you to download the data by hand into
`~/snap/flightgear/common/fgdata`. That folder is no longer used and can be
deleted:

    rm -rf ~/snap/flightgear/common/fgdata

## Joysticks

If FlightGear does not see your controller, check that the joystick
interface is connected (`snap connections flightgear`) and connect it:

    sudo snap connect flightgear:joystick

## Build it yourself

    git clone https://github.com/snapcrafters/flightgear.git
    cd flightgear
    snapcraft pack
    sudo snap install --dangerous flightgear_*.snap

## Report a problem

Problems with the snap itself (it won't start, missing files, permissions)
go to [this repo's issues](https://github.com/snapcrafters/flightgear/issues).
Problems with FlightGear itself go to the
[FlightGear issue tracker](https://gitlab.com/flightgear/flightgear/-/issues).

## Upstream

FlightGear is developed at <https://www.flightgear.org/>, source at
<https://gitlab.com/flightgear/flightgear>.
