package naive

// The words the built-in websites are put together from; see makeSite.

var (
	siteOwners = []string{
		"Anna", "Marek", "Elise", "Tom", "Ines", "Jonas", "Clara", "Peter", "Nadia", "Owen", "Mila", "Hugo", "Ruth",
		"Simon", "Lena", "Victor", "Greta", "Paul", "Maya", "Felix", "Nora", "Ivan", "Alice", "Daniel",
	}
	siteAdjectives = []string{
		"Quiet", "Small", "Northern", "Slow", "Paper", "Second", "Green", "Spare", "Early", "Long", "Blue", "Hidden",
		"Plain", "Salt", "Copper", "Winter", "Open", "Old",
	}
	siteNouns = []string{
		"Workshop", "Garden", "Kitchen", "Harbour", "Desk", "Lantern", "Orchard", "Attic", "Meadow", "Shelf", "Bench",
		"Window", "Field", "Bridge", "Notebook", "Path", "Kettle", "Ladder",
	}
	siteNames = []string{
		"{adj} {noun}", "The {adj} {noun}", "{owner}'s {noun}", "{owner} writes", "{adj} {noun} Notes", "{noun} & {adj}",
		"Notes by {owner}", "The {noun}", "{owner}'s {adj} {noun}",
	}
	siteTaglines = []string{
		"Things worth writing down.", "Notes on making, mending and growing.", "A few words, now and then.",
		"Weekend projects and other distractions.", "Kept mostly for myself.", "Slow notes from a small place.",
		"What I tried, and how it went.", "Odds and ends since a while ago.", "Unfinished, on purpose.",
		"Small things done by hand.", "An occasional journal.", "Written between other jobs.",
	}
	siteAbouts = []string{
		"I am {owner}. I keep this page to remember what I did and why. There is no schedule and no newsletter.",
		"This is {owner}'s corner of the web: a handful of plain pages, updated when there is something to say.",
		"My name is {owner}. By day I do something else entirely; this is where the rest ends up.",
		"Written by {owner}. No comments, no tracking, just pages. If something here is useful to you, good.",
		"{owner} here. I started this to stop losing notes on scraps of paper. It has mostly worked.",
		"Hello, I am {owner}. These are notes from evenings and weekends, lightly tidied up.",
	}
	siteSyllables = []string{
		"ba", "cor", "del", "fen", "gra", "hal", "jin", "kel", "lum", "mor", "nel", "ost", "pra", "quin", "ros", "sel", "tam",
		"ul", "ven", "wic", "yar", "zel",
	}
)

type siteTopic struct{ titles, sentences []string }

var siteTopics = []siteTopic{
	{[]string{"Bread again", "Notes on a sourdough loaf", "The slow loaf"}, []string{
		"The starter had been in the fridge for two weeks and took three feeds to wake up.",
		"I used a little more rye than last time, about a fifth of the flour.",
		"The dough felt wet at first but came together after the second fold.",
		"It went into the oven later than planned because I forgot to preheat the pot.",
		"The crust was darker than I like, though everyone else preferred it.",
		"Cutting it warm was a mistake, as always.",
		"Next time I will leave it overnight and bake before breakfast.",
	}},
	{[]string{"Tomatoes on the balcony", "A late start with tomatoes", "What grew this year"}, []string{
		"I sowed too early and the first seedlings grew long and thin.",
		"The second tray, started three weeks later, overtook them by June.",
		"Two plants per pot is one too many.",
		"Watering in the morning made more difference than any feed I tried.",
		"The small yellow ones ripened first and split after every heavy rain.",
		"I saved seed from the best plant and labelled the envelope this time.",
		"The basil next to them did better than anything else out there.",
	}},
	{[]string{"Fixing the old radio", "A radio from the attic", "It works again"}, []string{
		"It hummed loudly for a minute and then went silent, which at least narrowed things down.",
		"Two capacitors had leaked and one resistor had drifted far out of range.",
		"The dial cord was missing, so I made one from waxed thread.",
		"Finding the schematic took longer than the repair.",
		"I cleaned the switch contacts twice before the crackle stopped.",
		"The case needed only soap, water and some wax.",
		"It now sits in the kitchen and plays the news a little too warmly.",
	}},
	{[]string{"Along the river", "A walk upstream", "Sunday by the water"}, []string{
		"The path was still muddy from the week before, so we kept to the upper track.",
		"There were herons at the weir, three of them, ignoring each other.",
		"Somebody has rebuilt the little bridge and it no longer bounces.",
		"We turned back at the mill because the light was going.",
		"I counted eleven locks and forgot to write down the names.",
		"The café at the station was closed, so lunch was apples.",
		"It is about fourteen kilometres if you do not get lost in the reeds.",
	}},
	{[]string{"A shelf without screws", "The shelf is up", "Learning to cut joints"}, []string{
		"The wood came from an old bed frame and had more nails in it than I had hoped.",
		"I cut the first joint on the wrong side of the line and had to start again.",
		"A sharp chisel solves most of what I used to blame on the wood.",
		"Glue alone would have held it, but the wedges look better.",
		"Oil brought out a colour I did not expect from cheap pine.",
		"The wall is not straight, so neither is the shelf.",
		"It holds about forty books and one cat.",
	}},
	{[]string{"Books this season", "Read lately", "Three books and a half"}, []string{
		"I finished the long one at last, mostly on trains.",
		"The first hundred pages could have been twenty.",
		"The essays were better read one at a time, with days in between.",
		"I gave up on the thriller when the third twin appeared.",
		"The library copy had pencil notes by someone who disagreed with everything.",
		"A friend lent me the travel book and I have already lost its cover.",
		"Next on the pile is something short.",
	}},
	{[]string{"Moving the photos", "Sorting old pictures", "Ten years of photos"}, []string{
		"There were four copies of some folders and none of others.",
		"I sorted by year first and gave up on sorting by place.",
		"Half of the pictures were of receipts and parking spaces.",
		"The prints from the nineties scanned better than I feared.",
		"One drive clicked twice and never came back, which settled the question of backups.",
		"I kept about a third and do not miss the rest.",
		"The best ones are now on paper, in an album, where I actually look at them.",
	}},
	{[]string{"The bicycle in pieces", "New bearings", "A long evening with the bike"}, []string{
		"The noise turned out to be the bottom bracket and not the chain.",
		"Everything was seized, so it soaked in oil overnight.",
		"I drew a picture before taking the hub apart and was glad of it.",
		"The new bearings cost less than the tool to fit them.",
		"One ball rolled under the washing machine and is still there.",
		"The brakes needed new cables while I was at it.",
		"It runs so quietly now that people step out in front of me.",
	}},
	{[]string{"Soup for cold weeks", "One pot", "Lentils and patience"}, []string{
		"Onions first, for longer than any recipe admits.",
		"The lentils go in dry and need more water than you think.",
		"A spoon of vinegar at the end wakes the whole pot up.",
		"It is better on the second day and best on the third.",
		"I left out the bacon this time and nobody noticed.",
		"The recipe came from a neighbour, who says I still make it wrong.",
		"Bread on the side is not optional.",
	}},
	{[]string{"Drawing every day", "Thirty small drawings", "A month with a pencil"}, []string{
		"The rule was one drawing a day, no longer than ten minutes.",
		"By the second week I had run out of cups to draw.",
		"Hands are hard, and other people's hands are harder.",
		"Cheap paper helped, since there was nothing to spoil.",
		"I missed four days and did not make them up.",
		"The last page is not much better than the first, but it was easier.",
		"I will keep the habit and lose the rule.",
	}},
	{[]string{"Snow in the hills", "Two nights in the hut", "Up before the weather"}, []string{
		"The forecast said dry, and it was, until noon.",
		"The last hour up was slow and very quiet.",
		"The hut had a stove, six blankets and a guest book going back to 1974.",
		"We melted snow for tea because the tap had frozen.",
		"In the morning the whole valley was under cloud.",
		"Coming down took half the time and twice the attention.",
		"My boots are still drying in the hall.",
	}},
	{[]string{"Bees next door", "Watching the hives", "A jar of honey"}, []string{
		"The neighbour keeps two hives behind the shed and lets me watch.",
		"On warm days you can hear them from the kitchen.",
		"They ignored the flowers I planted for them and went for the ivy.",
		"I was stung once, and it was my own fault.",
		"The first harvest was small and very dark.",
		"He says one hive is calm and the other has opinions.",
		"We swapped a jar for a bag of apples.",
	}},
}
