-- The second server, which runs with the copy of the save, uses other ports. Never run it on the save itself, only run.sh should use it.
\set ON_ERROR_STOP on
begin;
update config."GameServerEndpoint" set "NetworkPort" = "NetworkPort" + 1000;
update config."ConnectServerDefinition" set "ClientListenerPort" = "ClientListenerPort" + 1000;
update config."ChatServerEndpoint" set "NetworkPort" = "NetworkPort" + 1000;
commit;
