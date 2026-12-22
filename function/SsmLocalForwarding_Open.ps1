function Open-SsmLocalForwarding
{
    [CmdletBinding()]
    [Alias('ssm_fwd')]
    param (
        [Parameter(Mandatory, Position = 0, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidatePattern('i-([0-9a-f]{17}|[0-9a-f]{8})')]
        [string]
        $InstanceId,

        [Parameter(Mandatory, Position = 1, ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [ValidateRange(0, 65535)]
        [int]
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
            $_inventory = Get-SSMInventory -Verbose:$false -Filter @{
                Key    = 'AWS:InstanceInformation.InstanceId'
                Values = $_instance_id
                Type   = 'Equal'
            }
        }
        catch {
            # Remove caught exception emitted into $Error list.
            Pop-ErrorRecord $_

            # Report error as non-terminating.
            $PSCmdlet.WriteError($_)

            # Exit early and move to the next piped item
            return
        }

        # Report and exit early if instance ID is not found.
        if (-not $_inventory) {
            Write-Error "Instance ID not found: $($_instance_id)."
            return
        }

        # Save a copy of the inventory data.
        # AgentType, AgentVersion, AvailabilityZone, AvailabilityZoneId, ComputerName, InstanceId, InstanceStatus,
        # IpAddress, PlatformName, PlatformType, PlatformVersion, ResourceType, SourceId, SourceType
        $_inventory_data = [PSCustomObject]($_inventory.Data['AWS:InstanceInformation'].Content[0] -as [hashtable])

        # Report and exit early if instance is not connected.
        $_status = $_inventory_data.InstanceStatus ?? 'Unknown'
        if ($_status -ne 'Active') {
            Write-Error "The instance is not in a valid state to accept connection. Instance State: $($_status)"
            return
        }

        try {
            $_uuid       = New-Guid
            $_listener   = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
            $_listener.Start()
            $_local_port = $_listener.LocalEndpoint.Port -as [string]
            $_listener.Stop()

            $_job_name = `
                $_profile_name, $_instance_id, $_instance_data.ComputerName, $_local_port, $_remote_port |
                Join-String -Separator '_'

            Start-ThreadJob `
                -ScriptBlock $_forwarding `
                -ArgumentList $_profile_name, $_instance_id, $_local_port, $_remote_port, $_uuid `
                -Name $_job_name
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