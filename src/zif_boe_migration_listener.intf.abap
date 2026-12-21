"! <p class="shorttext synchronized" lang="EN">Follows the migration of cheques one by one</p>
"! Called by {@link zif_boe_migration_processor} while a batch is running, so
"! that the outcome of every cheque can be stored before the next one is
"! posted. An implementation may commit; no change is pending when it is called.
INTERFACE zif_boe_migration_listener
  PUBLIC.

  "! Told right before the document of a cheque is posted. When the processing
  "! breaks off after this point, the document may or may not exist.
  "!
  "! @parameter posting_id        | Id of the cheque
  "! @raising   zcx_boe_migration | The note could not be stored; the cheque is not posted
  METHODS before_posting
    IMPORTING posting_id TYPE sysuuid_x16
    RAISING   zcx_boe_migration.

  "! Told once per cheque, when its outcome is known.
  "!
  "! @parameter outcome           | What became of the cheque
  "! @raising   zcx_boe_migration | The outcome could not be stored; the batch ends here
  METHODS after_cheque
    IMPORTING outcome TYPE zif_boe_migration_processor=>outcome
    RAISING   zcx_boe_migration.

ENDINTERFACE.
