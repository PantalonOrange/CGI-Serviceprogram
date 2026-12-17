**FREE
//- Copyright (c) 2021 - 2026 Christian Brunner
//-
//- Permission is hereby granted, free of charge, to any person obtaining a copy
//- of this software and associated documentation files (the "Software"), to deal
//- in the Software without restriction, including without limitation the rights
//- to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
//- copies of the Software, and to permit persons to whom the Software is
//- furnished to do so, subject to the following conditions:

//- The above copyright notice and this permission notice shall be included in all
//- copies or substantial portions of the Software.

//- THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
//- IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//- FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//- AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
//- LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
//- OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
//- SOFTWARE.

// Create servieprogram with folloing command:
// CRTSRVPGM SRVPGM(CGISRVR1) MODULE(CGISRVR1) EXPORT(*ALL)
//  SRCFILE(QSRVSRC) USRPRF(*OWNER) REPLACE(*YES) AUT(*USE) STGMDL(*SNGLVL)
//  TEXT('Webservice API-Serviceprovider over CGI')


/DEFINE CTL_SRVPGM
/INCLUDE QRPGLECPY,H_SPECS
CTL-OPT BNDDIR('QZHBCGI' :'QAXIS10HT');


/DEFINE COMPILE_CGISRVR1
/INCLUDE QRPGLEH,CGISRVR1_H


//#########################################################################
// get environment variables and handle incomming data
DCL-PROC getHTTPInput EXPORT;
 DCL-PI *N LIKEDS(InputParmDS_T) END-PI;

 /INCLUDE QRPGLECPY,GETENV
 /INCLUDE QRPGLECPY,QTMHRDSTIN

 DCL-DS ErrorDS LIKEDS(ErrorDS_T) INZ;
 DCL-DS InputParmDS LIKEDS(InputParmDS_T) INZ;

 DCL-S Receiver POINTER;
 DCL-S ContentLength INT(10) INZ;
 DCL-S BytesAvailable INT(10) INZ;
 //------------------------------------------------------------------------

 /INCLUDE QRPGLECPY,SQLOPTIONS

 Receiver = getEnvironmentVariable('REQUEST_METHOD' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.Method = %Str(Receiver);
 EndIf;

 Receiver = getEnvironmentVariable('CONTENT_LENGTH' :ErrorDS);
 If ( Receiver <> *NULL );
   ContentLength = %Int(%Str(Receiver));
 EndIf;

 Receiver = getEnvironmentVariable('CONTENT_TYPE' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.ContentType = %Lower(%Str(Receiver));
 EndIf;

 Monitor;
   InputParmDS.QueryString =
     %Str(getEnvironmentVariable('QUERY_STRING' :ErrorDS));
   On-Error;
     Clear InputParmDS.QueryString;
 EndMon;

 Receiver = getEnvironmentVariable('AUTH_TYPE' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.AuthType = %Str(Receiver);
 EndIf;

 Receiver = getEnvironmentVariable('REMOTE_USER' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.RemoteUser = %Str(Receiver);
 EndIf;

 Receiver = getEnvironmentVariable('REMOTE_ADDR' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.RemoteIP = %Str(Receiver);
 EndIf;

 Receiver = getEnvironmentVariable('REMOTE_HOST' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.RemoteHost = %Str(Receiver);
 EndIf;

 Receiver = getEnvironmentVariable('HTTP_USER_AGENT' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.UserAgent = %Str(Receiver);
 EndIf;

 Receiver = getEnvironmentVariable('PATH_INFO' :ErrorDS);
 If ( Receiver <> *NULL );
   InputParmDS.PathInfo = %Str(Receiver);
 Else;
   Receiver = getEnvironmentVariable('PATH_TRANSLATED' :ErrorDS);
   If ( Receiver <> *NULL );
     InputParmDS.PathInfo = %Str(Receiver);
   Else;
     Receiver = getEnvironmentVariable('SCRIPT_NAME' :ErrorDS);
     If ( Receiver <> *NULL );
       InputParmDS.PathInfo = %Str(Receiver);
     EndIf;
   EndIf;
 EndIf;

 Select;
   When ( InputParmDS.Method = 'GET' );
     If ( InputParmDS.QueryString <> '' );
       InputParmDS.SeperatedKeysDS = parseQueryString(InputParmDS.QueryString);
     EndIf;

   When ( InputParmDS.Method = 'POST' ) Or ( InputParmDS.Method = 'PUT' );
     Select;
       When ( %Scan('text/json' :InputParmDS.ContentType) > 0 ) Or
            ( %Scan('application/json' :InputParmDS.ContentType) > 0 );
         // json stream
         InputParmDS.Data = %Alloc(ContentLength);
         readStdIn(InputParmDS.Data :ContentLength :BytesAvailable :ErrorDS);
         InputParmDS.DataLength = BytesAvailable;
         If ( InputParmDS.QueryString <> '' );
           InputParmDS.SeperatedKeysDS = parseQueryString(InputParmDS.QueryString);
         EndIf;

       When ( %Scan('text/plain' :InputParmDS.ContentType) > 0 );
         // plain text
         InputParmDS.Data = %Alloc(ContentLength);
         readStdIn(InputParmDS.Data :ContentLength :BytesAvailable :ErrorDS);
         InputParmDS.DataLength = BytesAvailable;
         If ( InputParmDS.QueryString <> '' );
           InputParmDS.SeperatedKeysDS = parseQueryString(InputParmDS.QueryString);
         EndIf;

     EndSl;
   When ( InputParmDS.Method = 'DELETE' );
     If ( InputParmDS.QueryString <> '' );
       InputParmDS.SeperatedKeysDS = parseQueryString(InputParmDS.QueryString);
     EndIf;

 EndSl;

 writeAPILogEntry(InputParmDS);

 Return InputParmDS;

END-PROC;


//#########################################################################
// release allocated storage
DCL-PROC freeStorage EXPORT;
 DCL-PI *N;
  pInputParmDS LIKEDS(InputParmDS_T);
 END-PI;
 //------------------------------------------------------------------------

 If ( pInputParmDS.Data <> *NULL );
   Monitor;
    Dealloc(E) pInputParmDS.Data;
    On-Error;
   EndMon;
 EndIf;

END-PROC;


//#########################################################################
// write data to http-server
DCL-PROC writeHTTPOut EXPORT;
 DCL-PI *N;
  pData POINTER VALUE;
  pDataLength INT(10) CONST;
  pType UNS(3) CONST OPTIONS(*NOPASS);
 END-PI;

 /INCLUDE QRPGLECPY,QTMHWRSTOU

 DCL-DS ErrorDS LIKEDS(ErrorDS_T) INZ;

 DCL-S HTTPHeader CHAR(128) INZ;
 //------------------------------------------------------------------------

 If ( %Parms() = 3 );
   HTTPHeader = getHTTPHeader(pType);
   writeStdOut(%Addr(HTTPHeader) :%Len(%TrimR(HTTPHeader)) :ErrorDS);
 EndIf;

 If ( pData <> *NULL );
   writeStdOut(pData :pDataLength :ErrorDS);
 EndIf;

END-PROC;


//#########################################################################
// get http-header depending on input type
DCL-PROC getHTTPHeader EXPORT;
 DCL-PI *N CHAR(128);
  pType UNS(3) CONST;
 END-PI;

 DCL-S HTTPHeader CHAR(128) INZ;
 //------------------------------------------------------------------------

 Select;
   When ( pType = HTTP_JSON_OK );
     HTTPHeader = 'Status: 200 OK' + CRLF +
                   'Content-Type: application/json; charset=utf-8' + CRLF + CRLF;
   When ( pType = HTTP_PDF_OK );
     HTTPHeader = 'Status: 200 OK' + CRLF +
                   'Content-Type: application/pdf' + CRLF + CRLF;
   When ( pType = HTTP_OK );
     HTTPHeader = 'Status: 200 OK' + CRLF +
                   'Content-Type: text/plain' + CRLF + CRLF;
   When ( pType = HTTP_BAD_REQUEST );
     HTTPHeader = 'Status: 400' + CRLF +
                   'Content-Type: text/plain' + CRLF + CRLF;
   When ( pType = HTTP_UNAUTHORIZED );
     HTTPHeader = 'Status: 401' + CRLF +
                   'Content-Type: text/plain' + CRLF + CRLF;
   When ( pType = HTTP_FORBIDDEN );
     HTTPHeader = 'Status: 403' + CRLF +
                   'Content-Type: text/plain' + CRLF + CRLF;
   When ( pType = HTTP_NOT_FOUND );
     HTTPHeader = 'Status: 404' + CRLF +
                   'Content-Type: text/plain' + CRLF + CRLF;
 EndSl;

 Return HTTPHeader;

END-PROC;

//#########################################################################
// get value from http-server by field name
DCL-PROC getValueByName EXPORT;
 DCL-PI *N CHAR(128);
  pFieldName CHAR(128) CONST;
  pInputParmDS LIKEDS(InputParmDS_T) CONST;
 END-PI;

 DCL-S Index INT(5) INZ;
 DCL-S ExtractedValue CHAR(128) INZ;
 //------------------------------------------------------------------------

 Index = %Lookup(%TrimR(pFieldName) :pInputParmDS.SeperatedKeysDS(*).Field);
 If ( Index > 0 );
   ExtractedValue = pInputParmDS.SeperatedKeysDS(Index).ExtractedValue;
 EndIf;

 Return ExtractedValue;

END-PROC;

//#########################################################################
// translate data between different codepages
DCL-PROC translateData EXPORT;
 DCL-PI *N;
  pData POINTER CONST;
  pDataLength INT(10) CONST;
  pFromCCSID INT(10) CONST;
  pToCCSID INT(10) CONST;
 END-PI;

 /INCLUDE QRPGLECPY,ICONV
 DCL-DS iConvDS LIKEDS(iConv_T) INZ;
 //------------------------------------------------------------------------

 iConvDS.iConvHandler = pData;
 iConvDS.Length = pDataLength;
 FromDS.FromCCSID = pFromCCSID;
 ToDS.ToCCSID = pToCCSID;
 ToASCII = iConv_Open(ToDS :FromDS);
 If ( ToASCII.ICORV_A >= 0 );
   iConv(ToASCII :iConvDS.iConvHandler :iConvDS.Length :iConvDS.iConvHandler :iConvDS.Length);
 EndIf;
 iConv_Close(ToASCII);

END-PROC;

//#########################################################################
// encode stream to base64
DCL-PROC encodeBase64 EXPORT;
 DCL-PI *N CHAR(32000);
  pIncomingPointer POINTER CONST;
  pIncomingLength INT(10) CONST;
 END-PI;

 DCL-S EncodedLength INT(10) INZ;
 DCL-S EncodedString CHAR(32000) INZ;
 //------------------------------------------------------------------------

 Monitor;
   EncodedLength = encodeBase64Bin(%Addr(EncodedString) :pIncomingPointer :pIncomingLength);
   On-Error;
     Clear EncodedString;
 EndMon;

 Return EncodedString;

END-PROC;

//#########################################################################
// decode stream from base64
DCL-PROC decodeBase64 EXPORT;
 DCL-PI *N CHAR(32000);
  pIncomingPointer POINTER CONST;
 END-PI;

 DCL-S DecodedLength INT(10) INZ;
 DCL-S DecodedString CHAR(32000) INZ;
 //------------------------------------------------------------------------

 Monitor;
   DecodedLength = decodeBase64Bin(%Addr(DecodedString) :pIncomingPointer);
   On-Error;
     Clear DecodedString;
 EndMon;

 Return DecodedString;

END-PROC;

//#########################################################################
// get basic server informations
DCL-PROC getServerInformations EXPORT;
 DCL-PI *N LIKEDS(ServerInformationDS_T) END-PI;

 DCL-DS ServerInformationDS LIKEDS(ServerInformationDS_T) INZ;
 //------------------------------------------------------------------------

 Exec SQL SELECT IFNULL(msgf.message_text, CURRENT_SERVER),
                 system_version.created_system_version
            INTO :ServerInformationDS
            FROM TABLE(qsys2.object_statistics
                  (object_name => 'QSYS',
                   object_schema => 'QSYS',
                   objtypelist => '*LIB')) AS system_version
            CROSS JOIN qsys2.message_file_data msgf
            WHERE msgf.message_file_library = 'QHTTPSVR'
              AND msgf.message_file = 'QHTTPMSG'
              AND msgf.message_id = 'HTP1404';

 If ( SQLCode <> 0 );
   Reset ServerInformationDS;
 EndIf;

 Return ServerInformationDS;

END-PROC;

//#########################################################################
// send message to joblog
DCL-PROC sendMessageToJoblog EXPORT;
 DCL-PI *N;
  pMessage CHAR(256) CONST;
 END-PI;

 /INCLUDE QRPGLECPY,QMHSNDPM

 DCL-DS MessageHandlingDS QUALIFIED INZ;
  Length UNS(10);
  Key CHAR(4);
  Error CHAR(256);
 END-DS;
 //------------------------------------------------------------------------

 MessageHandlingDS.Length = %Len(%TrimR(pMessage));
 If ( MessageHandlingDS.Length >= 0 );
   sendProgramMessage('CPF9897' :CPFMSG :pMessage: MessageHandlingDS.Length
                      :'*DIAG'  :'*PGMBDY' :1 :MessageHandlingDS.Key
                      :MessageHandlingDS.Error);
 EndIf;

END-PROC;

//#########################################################################
// split incomming querystring (id=1&name=5 -> id=1 and name=5 etc)
DCL-PROC parseQueryString;
 DCL-PI *N LIKEDS(SeperatedKeysDS_T) DIM(MAX_SEP_KEYS);
  pQueryString CHAR(128) CONST;
  pSeperator CHAR(1) CONST OPTIONS(*NOPASS);
 END-PI;

 DCL-DS SeperatedKeysDS LIKEDS(SeperatedKeysDS_T) DIM(MAX_SEP_KEYS) INZ;
 DCL-DS ResultDS QUALIFIED DIM(MAX_SEP_KEYS) INZ;
  Element CHAR(128);
 END-DS;

 DCL-S Index INT(5) INZ;
 DCL-S RowsFetched INT(5) INZ;
 DCL-S Seperator CHAR(1) INZ;
 //------------------------------------------------------------------------

 If ( %Parms() = 1 );
   Seperator = '&';
 Else;
   Seperator = pSeperator;
 EndIf;

 Exec SQL DECLARE c_split_reader CURSOR FOR
           SELECT CAST(splitter.element AS VARCHAR(128))
             FROM TABLE(systools.split(:pQueryString, :Seperator)) AS splitter
            ORDER BY splitter.ordinal_position
            LIMIT :MAX_SEP_KEYS;
 Exec SQL OPEN c_split_reader;
 Exec SQL FETCH NEXT FROM c_split_reader FOR :MAX_SEP_KEYS ROWS INTO :ResultDS;
 RowsFetched = SQLEr3;
 Exec SQL CLOSE c_split_reader;

 For Index = 1 To RowsFetched;
   SeperatedKeysDS(Index) = seperateValues(ResultDS(Index) :'=');
 EndFor;

 Return SeperatedKeysDS;

END-PROC;

//#########################################################################
// split single query (id=1 -> id and 1 etc)
DCL-PROC seperateValues;
 DCL-PI *N LIKEDS(SeperatedKeysDS_T);
  pValues CHAR(128) CONST;
  pSeperator CHAR(1) CONST OPTIONS(*NOPASS);
 END-PI;

 DCL-DS SeperatedKeysDS LIKEDS(SeperatedKeysDS_T) INZ;
 DCL-DS ResultDS QUALIFIED DIM(2) INZ;
  Element CHAR(128);
 END-DS;

 DCL-S Seperator CHAR(1) INZ;
 //------------------------------------------------------------------------

 If ( %Parms() = 1 );
   Seperator = '=';
 Else;
   Seperator = pSeperator;
 EndIf;

 Exec SQL DECLARE c_seperate_reader CURSOR FOR
           SELECT CAST(seperator.element AS VARCHAR(128))
             FROM TABLE(systools.split(:pValues, :Seperator)) AS seperator
            ORDER BY seperator.ordinal_position
            LIMIT 2;
 Exec SQL OPEN c_seperate_reader;
 Exec SQL FETCH NEXT FROM c_seperate_reader FOR 2 ROWS INTO :ResultDS;
 Exec SQL CLOSE c_seperate_reader;

 SeperatedKeysDS.Field = ResultDS(1).Element;
 SeperatedKeysDS.ExtractedValue = ResultDS(2).Element;

 Return SeperatedKeysDS;

END-PROC;

//#########################################################################
// Write log entry
DCL-PROC writeAPILogEntry;
 DCL-PI *N;
  pInputParmDS LIKEDS(InputParmDS_T) CONST;
 END-PI;

 DCL-S Data CHAR(16000) INZ;
 //------------------------------------------------------------------------

 If ( pInputParmDS.Data <> *NULL ) And ( pInputParmDS.DataLength > 0 );
   // Try to geht the data from posted buffer
   Monitor;
     Data = %Str(pInputParmDS.Data);
     translateData(%Addr(Data) :pInputParmDS.DataLength :UTF8 :LOCAL_CCSID);
     If ( Data <> '' ) And ( pInputParmDS.DataLength > 0 );
       Data = %SubSt(Data :1 :pInputParmDS.DataLength);
     EndIf;
     On-Error;
       Reset Data;
   EndMon;
 Else;
   Reset Data;
 EndIf;

 Exec SQL INSERT INTO logapi
              -- Write log entry
          (api_user, api_method, api_content_type, api_authorization_type,
           api_remote_ip, api_remote_host, api_user_agent, api_query_string,
           api_path_info, api_post_data)
          VALUES(NULLIF(RTRIM(:pInputParmDS.RemoteUser), ''),
                 NULLIF(RTRIM(:pInputParmDS.Method), ''),
                 NULLIF(RTRIM(:pInputParmDS.ContentType), ''),
                 NULLIF(RTRIM(:pInputParmDS.AuthType), ''),
                 NULLIF(RTRIM(:pInputParmDS.RemoteIP), ''),
                 NULLIF(RTRIM(:pInputParmDS.RemoteHost), ''),
                 NULLIF(RTRIM(:pInputParmDS.UserAgent), ''),
                 NULLIF(RTRIM(:pInputParmDS.QueryString), ''),
                 NULLIF(RTRIM(:pInputParmDS.PathInfo), ''),
                 NULLIF(RTRIM(:Data), ''));

END-PROC;