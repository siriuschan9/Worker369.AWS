function Open-SsmLocalFowarding
{
    [CmdletBinding()]
    [Alias('ssm_fwd')]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [string]
        $InstanceId,

        [Parameter(Mandatory, Position = 1, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [string]
        $RemotePort
    )

    BEGIN
    {
        if (-not ($_profile_name = $Global:StoredAWSCredentials -as [string])) {
            $_error_record = New-ErrorRecord `
                -ErrorId 'Default AWS Credential Not Set' `
                -ErrorMessage 'Default AWS Credential Has Not Been Set In the Shell' `
                -ErrorCategory ObjectNotFound
            $PSCmdlet.ThrowTerminatingError($_error_record)
        }

        $_forwarding = {
            param($ProfileName, $InstanceId, $LocalPort, $RemotePort, $Uuid)
            $_params = @{
                Verbose      = $false
                DocumentName = 'AWS-StartPortForwardingSession'
                Parameter    = @{localPortNumber = $LocalPort; portNumber = $RemotePort}
                Target       = $InstanceId
                Reason       = $Uuid
                ProfileName  = $ProfileName
            }
            Start-SSMSession @_params
        }
    }

    PROCESS
    {
        $_instance_id = $InstanceId
        $_remote_port = $RemotePort

        try {
            $_uuid       = New-Guid
            $_listener   = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
            $_listener.Start()
            $_local_port = $_listener.LocalEndpoint.Port -as [string]
            $_listener.Stop()

            Start-ThreadJob `
                -ScriptBlock $_forwarding `
                -ArgumentList $_profile_name, $_instance_id, $_local_port, $_remote_port, $_uuid `
                -Name "$($_profile_name)_$($_instance_id)_$($_local_port)_$($_remote_port)_$($_uuid)"
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)
        }
        finally {
            $_listener.Dispose()
        }
    }
}