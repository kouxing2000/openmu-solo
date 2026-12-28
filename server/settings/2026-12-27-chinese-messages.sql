-- The messages of the server are Chinese for the accounts which exist already, e.g. the test accounts of a new database.
-- New accounts take the language of the admin panel. In the game, /language en changes it back.
-- For a stopped server. psql -d openmu -f <this file>
\set ON_ERROR_STOP on
update data."Account" set "LanguageIsoCode"='zh' where "LanguageIsoCode"='en';
