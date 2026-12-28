# LexiNote data sources

## Bundled vocabulary

The app's built-in vocabulary is stored in `LexiNote/starter_words.json`. It is the
single source of truth for the 6,624 bundled entries, including meanings, examples,
levels, senses, and topics.

The topic index is stored separately in `LexiNote/starter_topics.json` so the app can
show all built-in topics without scanning the full vocabulary file during startup.

## Origin and licenses

The headwords, parts of speech, and CEFR levels are based on the English datasets of
[Open Language Profiles](https://github.com/openlanguageprofiles/olp-en-cefrj):

- **The CEFR-J Wordlist Version 1.5.** Compiled by Yukio Tono, Tokyo University of
  Foreign Studies. Retrieved from http://www.cefr-j.org/download.html. The copyright
  belongs to Tono Laboratory at TUFS. The dataset may be used for research and
  commercial purposes with no charge, provided that it is cited properly.
- **Octanove Vocabulary Profile C1/C2 (ver 1.0).** Created by Octanove Labs. Licensed
  under [Creative Commons Attribution-ShareAlike 4.0 International](https://creativecommons.org/licenses/by-sa/4.0/).

## Changes made in this project

- Added Traditional Chinese meanings, example sentences with translations, multiple
  senses per part of speech, and topic classification: **[describe how these were made:
  written by the author / generated with AI assistance / other sources]**.
- Merged and reformatted the data into `starter_words.json` and `starter_topics.json`.

Because the data was adapted from material licensed under CC BY-SA 4.0,
`starter_words.json` and `starter_topics.json` are shared under the same license.
Neither the CEFR-J project nor Open Language Profiles is responsible for any
inaccuracies in this adapted dataset.
