"! <p class="shorttext synchronized" lang="EN">The migration of a run cannot be started or continued</p>
"! Raised when the frame around the cheques fails: the job cannot be scheduled,
"! or the run cannot be read or saved. What is wrong with a single cheque is an
"! outcome of {@link zif_boe_migration_processor}, never this exception. The
"! text is set with the MESSAGE addition of RAISE EXCEPTION.
CLASS zcx_boe_migration DEFINITION
  PUBLIC
  INHERITING FROM zcx_boe_error
  FINAL
  CREATE PUBLIC.

  PUBLIC SECTION.
    "! @parameter textid   | Fixed text id; initial when the message is set at raise time
    "! @parameter previous | The exception that caused this one
    METHODS constructor
      IMPORTING textid   LIKE if_t100_message=>t100key OPTIONAL
                previous LIKE previous OPTIONAL.

ENDCLASS.



CLASS zcx_boe_migration IMPLEMENTATION.

  METHOD constructor ##ADT_SUPPRESS_GENERATION.
    super->constructor( textid   = textid
                        previous = previous ).
  ENDMETHOD.

ENDCLASS.
