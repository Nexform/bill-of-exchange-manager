*"* use this source file for the definition and implementation of
*"* local helper classes, interface definitions and type
*"* declarations

"! <p class="shorttext" lang="EN">The text of an exception as message of an adapter</p>
CLASS lcl_message DEFINITION FINAL CREATE PRIVATE.
  PUBLIC SECTION.
    CLASS-METHODS of
      IMPORTING error         TYPE REF TO zcx_boe_error
      RETURNING VALUE(result) TYPE zif_boe_posting=>message.

  PRIVATE SECTION.
    CONSTANTS error_severity TYPE symsgty VALUE 'E'.
ENDCLASS.


CLASS lcl_message IMPLEMENTATION.
  METHOD of.
    result = VALUE #( id         = error->if_t100_message~t100key-msgid
                      number     = error->if_t100_message~t100key-msgno
                      severity   = error_severity
                      variable_1 = error->if_t100_dyn_msg~msgv1
                      variable_2 = error->if_t100_dyn_msg~msgv2
                      variable_3 = error->if_t100_dyn_msg~msgv3
                      variable_4 = error->if_t100_dyn_msg~msgv4 ).
  ENDMETHOD.
ENDCLASS.


"! <p class="shorttext" lang="EN">Listener of a caller that waits for the result</p>
CLASS lcl_silent_listener DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES zif_boe_migration_listener.
ENDCLASS.


CLASS lcl_silent_listener IMPLEMENTATION.
  METHOD zif_boe_migration_listener~before_posting ##NEEDED.
  ENDMETHOD.

  METHOD zif_boe_migration_listener~after_cheque ##NEEDED.
  ENDMETHOD.
ENDCLASS.


"! <p class="shorttext" lang="EN">Stands in for a registered adapter that cannot be used</p>
"! Answers every question with the reason. It cannot tell whether a document
"! exists: the adapter that posted it is the one that is missing now.
CLASS lcl_unusable_adapter DEFINITION FINAL.
  PUBLIC SECTION.
    INTERFACES zif_boe_posting.

    METHODS constructor
      IMPORTING reason TYPE zif_boe_posting=>message.

  PRIVATE SECTION.
    DATA reason TYPE zif_boe_posting=>message.

    METHODS raise_reason
      RAISING zcx_boe_posting.
ENDCLASS.


CLASS lcl_unusable_adapter IMPLEMENTATION.
  METHOD constructor.
    me->reason = reason.
  ENDMETHOD.

  METHOD zif_boe_posting~check.
    result = VALUE #( ( reason ) ).
  ENDMETHOD.

  METHOD zif_boe_posting~post.
    raise_reason( ).
  ENDMETHOD.

  METHOD zif_boe_posting~reverse.
    raise_reason( ).
  ENDMETHOD.

  METHOD zif_boe_posting~find_document.
    raise_reason( ).
  ENDMETHOD.

  METHOD raise_reason.
    RAISE EXCEPTION NEW zcx_boe_posting( messages = VALUE #( ( reason ) ) ).
  ENDMETHOD.
ENDCLASS.
