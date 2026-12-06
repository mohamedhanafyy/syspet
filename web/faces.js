// SysPet faces - the 7 moods of Sudo the parrot.
// Each mood has: an ASCII face (crest on top, hooked beak in the middle,
// wings and perch at the bottom), a colour, and sentences. Parrots repeat
// things, so every sentence says its key words twice.
// String.raw keeps the backslashes of the drawing exactly as typed.

const PET_NAME = "Sudo";

const FACES = {
  Happy: {
    color: "#7CFC8A",
    art: String.raw`
        \\ | //
       .-'"""'-.
      /  ^   ^  \
     |    ___    |
     |    \ /    |
      \    V    /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====`,
    sentences: [
      "All good! All good! Squawk!",
      "Pretty system! Pretty system!",
      "Sudo is happy! Sudo is happy!",
    ],
  },

  Tired: {
    color: "#FFB347",
    art: String.raw`
        .  |  .
       .-'"""'-.
      /  _   _  \
     |   -   -   |
     |    \ /    |
      \    V    /   ~
       '-.___.-'  ~
      /|  . .  |\
     / |  . .  | \
   ====\_______/====`,
    sentences: [
      "Too much work... too much work...",
      "CPU so heavy... CPU so heavy... *yawn*",
    ],
  },

  Hungry: {
    color: "#F4D35E",
    art: String.raw`
        \\ | //
       .-'"""'-.
      /  o   o  \
     |    ___    |
     |   / _ \   |
      \  \___/  /
       '-.___.-'   * crumbs *
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====`,
    sentences: [
      "Feed me disk space! Feed me disk space!",
      "Disk is empty! Disk is empty! Crackers please!",
    ],
  },

  Feverish: {
    color: "#FF6B6B",
    art: String.raw`
        ~  |  ~
       .-'"""'-.   _
      /  @   @  \ | |
     | *  ___  * || |
     |    \ /    ||_|
      \    V    /(___)
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====`,
    sentences: [
      "Hot hot! Something's wrong! Something's wrong!",
      "Zombies in my nest! Zombies in my nest!",
    ],
  },

  Scared: {
    color: "#C77DFF",
    art: String.raw`
       | | | | |
       .-'"""'-.
      /  O   O  \
     |    ___    |  !!
     |   / _ \   |
      \  \___/  /
       '-.___.-'
     \\|  ~ ~  |//
       |  ~ ~  |
   ====\_______/====`,
    sentences: [
      "Intruder! Intruder! SQUAWK!",
      "Who's there?! Who's there?!",
    ],
  },

  Worried: {
    color: "#4FC3F7",
    art: String.raw`
        \\ | //
       .-'"""'-.
      /  \   /  \ '
     |   o   o   |
     |    \ /    |
      \   _V_   /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====`,
    sentences: [
      "Trouble coming... trouble coming...",
      "I have a bad feeling! A bad feeling!",
    ],
  },

  Sleeping: {
    color: "#8E9AAF",
    art: String.raw`
         ~ ~ ~       z
       .-'"""'-.   Z
      /         \ z
     |   -   -   |
     |    \ /    |
      \    V    /
       '-.___.-'
      /|  ~ ~  |\
     / |  ~ ~  | \
   ====\_______/====`,
    sentences: [
      "zzz... crackers... crackers... zzz",
      "Shhh... system sleeping... sleeping...",
    ],
  },
};
