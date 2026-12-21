"! <p class="shorttext synchronized" lang="EN">Reads a migration run and stores what became of it</p>
"! The migration run as the background job sees it. One object serves one run,
"! from {@link zif_boe_migration_store.METH:start} to
"! {@link zif_boe_migration_store.METH:finish}; in between it follows the
"! processor as its listener. Every method commits what it has changed.
INTERFACE zif_boe_migration_store
  PUBLIC.

  INTERFACES zif_boe_migration_listener.

  "! Takes the run over for processing and hands out its cheques.
  "!
  "! @parameter run_uuid          | The run
  "! @parameter result            | Every cheque of the run that is not migrated yet
  "! @raising   zcx_boe_migration | The run is not waiting for its migration, or it is locked
  METHODS start
    IMPORTING run_uuid      TYPE sysuuid_x16
    RETURNING VALUE(result) TYPE zif_boe_migration_processor=>batch
    RAISING   zcx_boe_migration.

  "! Closes the processing: the run gets the status that follows from its cheques.
  "!
  "! @raising zcx_boe_migration | The run could not be saved
  METHODS finish
    RAISING zcx_boe_migration.

ENDINTERFACE.
